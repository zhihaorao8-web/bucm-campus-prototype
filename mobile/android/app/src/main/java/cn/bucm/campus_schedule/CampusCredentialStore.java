package cn.bucm.campus_schedule;

import android.content.Context;
import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyPermanentlyInvalidatedException;
import android.security.keystore.KeyProperties;
import android.system.Os;
import android.system.OsConstants;
import android.util.AtomicFile;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileDescriptor;
import java.io.FileInputStream;
import java.io.FileNotFoundException;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.InvalidKeyException;
import java.security.Key;
import java.security.KeyStore;
import java.security.ProviderException;
import java.security.UnrecoverableKeyException;
import java.util.Arrays;
import java.util.UUID;
import java.util.function.BooleanSupplier;
import javax.crypto.Cipher;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;
import javax.crypto.spec.GCMParameterSpec;
import org.json.JSONException;
import org.json.JSONObject;

/** A single opt-in credential pair, encrypted before it reaches disk. */
final class CampusCredentialStore {
    static final class Credentials {
        final String account;
        final String password;
        final String reservation;

        Credentials(String account, String password, String reservation) {
            this.account = account;
            this.password = password;
            this.reservation = reservation;
        }

        @Override
        public String toString() {
            return "Credentials(redacted)";
        }
    }

    private static final String KEY_ALIAS = "campus_login_credentials_v1";
    private static final String KEY_STORE = "AndroidKeyStore";
    private static final String TRANSFORMATION = "AES/GCM/NoPadding";
    private static final String FILE_NAME = "campus-login-v1.enc";
    private static final int GCM_TAG_BITS = 128;
    private static final int GCM_TAG_BYTES = 16;
    private final AtomicFile file;
    private final AtomicFile teachingGrant;

    // Activity recreation can briefly leave two executor queues alive.
    private static CampusCredentialStore instance;

    static synchronized CampusCredentialStore get(Context context) {
        if (instance == null) instance = new CampusCredentialStore(context);
        return instance;
    }

    private CampusCredentialStore(Context context) {
        file = new AtomicFile(new File(context.getNoBackupFilesDir(), FILE_NAME));
        teachingGrant = new AtomicFile(new File(context.getNoBackupFilesDir(), "teaching-consent-v1.enc"));
    }

    private static boolean isValid(String account, String password) {
        return account != null && !account.trim().isEmpty() && account.length() <= 128
                && password != null && !password.isEmpty() && password.length() <= 1024;
    }

    synchronized void save(String account, String password, BooleanSupplier current) throws Exception {
        if (!isValid(account, password)) {
            throw new IllegalArgumentException("INVALID_CREDENTIALS");
        }
        String normalizedAccount = account.trim();
        Cipher cipher = initEncryptCipher();
        byte[] iv = cipher.getIV();
        if (iv == null || iv.length < 1 || iv.length > 32) {
            throw new GeneralSecurityException("INVALID_IV");
        }
        byte[] plain = new JSONObject()
                .put("account", normalizedAccount)
                .put("password", password)
                .toString()
                .getBytes(StandardCharsets.UTF_8);
        byte[] encrypted;
        try {
            encrypted = cipher.doFinal(plain);
        } finally {
            Arrays.fill(plain, (byte) 0);
        }
        byte[] record = ByteBuffer.allocate(2 + iv.length + encrypted.length)
                .put(CredentialRecovery.READY).put((byte) iv.length).put(iv).put(encrypted).array();
        write(record, current);
        // A fresh IV also invalidates the previous grant if deletion fails.
        teachingGrant.delete();
    }

    private void write(byte[] record, BooleanSupplier current) throws Exception {
        if (!current.getAsBoolean()) throw new IOException("CREDENTIAL_STALE");
        FileOutputStream output = file.startWrite();
        try {
            output.write(record);
            output.getFD().sync();
            if (!current.getAsBoolean()) throw new IOException("CREDENTIAL_STALE");
        } catch (Exception error) {
            file.failWrite(output);
            throw error;
        }
        // AtomicFile can log rename/sync failures without throwing. Never
        // release the password on a merely attempted transition.
        file.finishWrite(output);
        FileDescriptor directory = Os.open(file.getBaseFile().getParent(), OsConstants.O_RDONLY, 0);
        try {
            Os.fsync(directory);
        } finally {
            Os.close(directory);
        }
        CredentialRecovery.verifyWrite(record, file.readFully());
    }

    private byte[] readRecord() throws IOException {
        try (FileInputStream input = file.openRead()) {
            int limit = CredentialRecovery.MAX_BYTES + 1;
            ByteArrayOutputStream output = new ByteArrayOutputStream();
            byte[] buffer = new byte[4096];
            int remaining = limit;
            while (remaining > 0) {
                int read = input.read(buffer, 0, Math.min(buffer.length, remaining));
                if (read < 0) {
                    break;
                }
                output.write(buffer, 0, read);
                remaining -= read;
            }
            return output.toByteArray();
        } catch (FileNotFoundException missing) {
            return null;
        }
    }

    private boolean matchesGrant(SecretKey key, byte[] envelope) throws IOException {
        return teachingGrant.getBaseFile().length() == TeachingConsent.SIZE
                && TeachingConsent.valid(key, envelope, teachingGrant.readFully());
    }

    synchronized boolean teachingEnabled() throws Exception {
        if (!teachingGrant.getBaseFile().isFile()) return false;
        byte[] binding = CredentialRecovery.binding(readRecord());
        if (binding == null) return false;
        Key key = keyStore().getKey(KEY_ALIAS, null);
        return key instanceof SecretKey && matchesGrant((SecretKey) key, binding);
    }

    synchronized boolean setTeachingEnabled(boolean enabled) throws Exception {
        if (!enabled) {
            teachingGrant.delete();
            return !teachingGrant.getBaseFile().exists();
        }
        byte[] binding = CredentialRecovery.binding(readRecord());
        if (binding == null) return false;
        Key key = keyStore().getKey(KEY_ALIAS, null);
        if (!(key instanceof SecretKey)) return false;
        byte[] grant = TeachingConsent.issue((SecretKey) key, binding);
        FileOutputStream output = teachingGrant.startWrite();
        try {
            output.write(grant);
            teachingGrant.finishWrite(output);
        } catch (Exception error) {
            teachingGrant.failWrite(output);
            throw error;
        }
        return teachingEnabled();
    }

    synchronized boolean confirm(String reservation, BooleanSupplier current) throws Exception {
        if (!keyStore().containsAlias(KEY_ALIAS)) return false;
        byte[] data = readRecord();
        if (data == null || data.length > CredentialRecovery.MAX_BYTES) return false;
        byte[] ready = CredentialRecovery.confirm(data, reservation);
        if (ready == null) return false;
        write(ready, current);
        return true;
    }

    synchronized Credentials takeForRecovery(boolean teachingQuery, BooleanSupplier current) throws Exception {
        if (!current.getAsBoolean()) return null;
        byte[] data = readRecord();
        if (data == null) {
            return null;
        }
        if (data.length <= 2 + GCM_TAG_BYTES || data.length > CredentialRecovery.MAX_BYTES) {
            file.delete();
            return null;
        }
        if (data[0] != CredentialRecovery.READY || data.length > CredentialRecovery.MAX_READY_BYTES) {
            return null;
        }
        int ivLength = data[1] & 0xFF;
        if (ivLength < 1 || ivLength > 32 || data.length <= 2 + ivLength + GCM_TAG_BYTES) {
            file.delete();
            return null;
        }
        KeyStore store = keyStore();
        if (!store.containsAlias(KEY_ALIAS)) {
            file.delete();
            return null;
        }
        Key key = store.getKey(KEY_ALIAS, null);
        if (!(key instanceof SecretKey)) {
            file.delete();
            deleteKeyQuietly();
            return null;
        }
        // Verify against the exact bytes about to be decrypted, outside the
        // credential repair path. A damaged grant cannot erase the password.
        if (teachingQuery && !matchesGrant((SecretKey) key, data)) return null;
        if (!current.getAsBoolean()) return null;
        byte[] plain = null;
        UUID reservation = UUID.randomUUID();
        Credentials saved;
        try {
            Cipher cipher = Cipher.getInstance(TRANSFORMATION);
            cipher.init(Cipher.DECRYPT_MODE, key, new GCMParameterSpec(GCM_TAG_BITS, data, 2, ivLength));
            plain = cipher.doFinal(data, 2 + ivLength, data.length - 2 - ivLength);
            JSONObject json = new JSONObject(new String(plain, StandardCharsets.UTF_8));
            Object rawAccount = json.opt("account");
            Object rawPassword = json.opt("password");
            String account = rawAccount instanceof String ? (String) rawAccount : null;
            String password = rawPassword instanceof String ? (String) rawPassword : null;
            if (!isValid(account, password)) {
                file.delete();
                return null;
            }
            saved = new Credentials(account.trim(), password, reservation.toString());
        } catch (GeneralSecurityException | ProviderException | JSONException | IllegalArgumentException error) {
            file.delete();
            if (error instanceof KeyPermanentlyInvalidatedException
                    || error instanceof InvalidKeyException
                    || error instanceof UnrecoverableKeyException
                    || error instanceof ProviderException) {
                deleteKeyQuietly();
            }
            return null;
        } finally {
            if (plain != null) {
                Arrays.fill(plain, (byte) 0);
            }
        }
        write(CredentialRecovery.pause(data, reservation), current);
        return saved;
    }

    synchronized boolean hasSaved(boolean requireReady) {
        try {
            byte[] data = readRecord();
            if (data == null || data.length <= 2 + GCM_TAG_BYTES || data.length > CredentialRecovery.MAX_BYTES) {
                return false;
            }
            return (!requireReady || CredentialRecovery.isValidReadyRecord(data, 0, data.length))
                    && keyStore().containsAlias(KEY_ALIAS);
        } catch (Exception ignored) {
            return false;
        }
    }

    synchronized void clear() throws Exception {
        // Destroying the key also invalidates any stale ciphertext.
        Exception keyError = null;
        try {
            KeyStore store = keyStore();
            if (store.containsAlias(KEY_ALIAS)) {
                store.deleteEntry(KEY_ALIAS);
            }
        } catch (Exception error) {
            keyError = error;
        } finally {
            teachingGrant.delete();
            file.delete();
        }
        if (file.getBaseFile().exists() || teachingGrant.getBaseFile().exists()) {
            throw new IOException("CREDENTIAL_FILE_REMAINS");
        }
        if (keyError != null) {
            throw keyError;
        }
    }

    private Cipher initEncryptCipher() throws Exception {
        try {
            return createEncryptCipher(getOrCreateKey());
        } catch (GeneralSecurityException | ProviderException error) {
            deleteKeyQuietly();
            return createEncryptCipher(generateKey());
        }
    }

    private static Cipher createEncryptCipher(SecretKey key) throws Exception {
        Cipher cipher = Cipher.getInstance(TRANSFORMATION);
        cipher.init(Cipher.ENCRYPT_MODE, key);
        return cipher;
    }

    private SecretKey getOrCreateKey() throws Exception {
        KeyStore store = keyStore();
        if (store.containsAlias(KEY_ALIAS)) {
            Key existing = store.getKey(KEY_ALIAS, null);
            if (existing instanceof SecretKey) {
                return (SecretKey) existing;
            }
            deleteKeyQuietly();
        }
        return generateKey();
    }

    private static SecretKey generateKey() throws Exception {
        KeyGenerator generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEY_STORE);
        generator.init(new KeyGenParameterSpec.Builder(
                KEY_ALIAS, KeyProperties.PURPOSE_ENCRYPT | KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build());
        return generator.generateKey();
    }

    private static void deleteKeyQuietly() {
        try {
            KeyStore store = keyStore();
            if (store.containsAlias(KEY_ALIAS)) {
                store.deleteEntry(KEY_ALIAS);
            }
        } catch (Exception ignored) {
        }
    }

    private static KeyStore keyStore() throws Exception {
        KeyStore store = KeyStore.getInstance(KEY_STORE);
        store.load(null);
        return store;
    }
}
