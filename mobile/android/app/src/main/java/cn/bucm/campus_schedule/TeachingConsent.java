package cn.bucm.campus_schedule;

import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.util.Arrays;
import javax.crypto.Cipher;
import javax.crypto.SecretKey;
import javax.crypto.spec.GCMParameterSpec;

/** A separate, authenticated opt-in for one encrypted credential file. */
final class TeachingConsent {
    private static final String ENTRY =
            "https://cas.bucm.edu.cn/cas/login?service=https%3A%2F%2Fjw.bucm.edu.cn%2F";
    private static final byte[] PURPOSE =
            "campus-teaching-query-v1".getBytes(StandardCharsets.US_ASCII);
    private static final int IV_BYTES = 12;
    private static final int TAG_BITS = 128;
    static final int SIZE = IV_BYTES + TAG_BITS / 8 + 1;

    private TeachingConsent() {}

    static boolean allows(Object address, Object purpose) {
        return ENTRY.equals(address) && ("exam".equals(purpose)
                || "grade".equals(purpose) || "fitness".equals(purpose));
    }

    // The credential ciphertext is associated data. Checking the grant never
    // requires decrypting an account or password, even on an upgraded install.
    static byte[] issue(SecretKey key, byte[] binding) throws GeneralSecurityException {
        Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
        cipher.init(Cipher.ENCRYPT_MODE, key);
        byte[] iv = cipher.getIV();
        if (iv.length != IV_BYTES) throw new GeneralSecurityException("Invalid IV");
        cipher.updateAAD(PURPOSE);
        cipher.updateAAD(binding);
        byte[] sealed = cipher.doFinal(new byte[]{1});
        byte[] result = Arrays.copyOf(iv, SIZE);
        System.arraycopy(sealed, 0, result, IV_BYTES, sealed.length);
        return result;
    }

    static boolean valid(SecretKey key, byte[] binding, byte[] grant) {
        if (grant == null || grant.length != SIZE) return false;
        try {
            Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
            cipher.init(Cipher.DECRYPT_MODE, key, new GCMParameterSpec(TAG_BITS, grant, 0, IV_BYTES));
            cipher.updateAAD(PURPOSE);
            cipher.updateAAD(binding);
            return Arrays.equals(new byte[]{1}, cipher.doFinal(grant, IV_BYTES, SIZE - IV_BYTES));
        } catch (GeneralSecurityException | RuntimeException ignored) {
            return false;
        }
    }
}
