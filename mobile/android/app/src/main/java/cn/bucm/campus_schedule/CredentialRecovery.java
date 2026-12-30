package cn.bucm.campus_schedule;

import java.io.IOException;
import java.nio.ByteBuffer;
import java.util.Arrays;
import java.util.UUID;

/**
 * The original v1 encrypted record is ready. A paused record wraps exactly
 * that ciphertext, without decrypting it for status checks or confirmation.
 * Every reservation gets a fresh id, even for the same saved credentials.
 */
final class CredentialRecovery {
    static final byte READY = 1;
    private static final byte PAUSED = 2;
    // Zero is never a valid v1 IV length. A damaged version byte cannot
    // turn a paused record into a readable v1 record.
    private static final int HEADER = 2 + 2 * Long.BYTES;
    private static final int GCM_TAG_BYTES = 16;
    private static final int MIN_IV_BYTES = 1;
    private static final int MAX_IV_BYTES = 32;
    static final int MAX_READY_BYTES = 16 * 1024;
    static final int MAX_BYTES = HEADER + MAX_READY_BYTES;

    private CredentialRecovery() {}

    static void verifyWrite(byte[] expected, byte[] actual) throws IOException {
        if (!Arrays.equals(expected, actual)) throw new IOException("WRITE_UNCONFIRMED");
    }

    static boolean isValidReadyRecord(byte[] data, int offset, int length) {
        if (data == null || offset < 0 || length <= 2 + GCM_TAG_BYTES
                || length > MAX_READY_BYTES || offset > data.length - length) {
            return false;
        }
        if (data[offset] != READY) {
            return false;
        }
        int ivLength = data[offset + 1] & 0xFF;
        return ivLength >= MIN_IV_BYTES && ivLength <= MAX_IV_BYTES
                && length > 2 + ivLength + GCM_TAG_BYTES;
    }

    static byte[] pause(byte[] ready, UUID id) throws IOException {
        if (id == null || !isValidReadyRecord(ready, 0, ready == null ? 0 : ready.length)) {
            throw new IOException("NOT_READY");
        }
        return ByteBuffer.allocate(HEADER + ready.length)
                .put(PAUSED).put((byte) 0)
                .putLong(id.getMostSignificantBits()).putLong(id.getLeastSignificantBits())
                .put(ready).array();
    }

    // The grant binds to the original v1 ciphertext. A reservation changes
    // readiness only, never the account shown in consent settings.
    static byte[] binding(byte[] record) {
        if (record == null) return null;
        if (isValidReadyRecord(record, 0, record.length)) return record;
        return isPaused(record) ? Arrays.copyOfRange(record, HEADER, record.length) : null;
    }

    private static boolean isPaused(byte[] paused) {
        return paused != null && paused.length > HEADER + 2 + GCM_TAG_BYTES
                && paused.length <= MAX_BYTES && paused[0] == PAUSED && paused[1] == 0
                && isValidReadyRecord(paused, HEADER, paused.length - HEADER);
    }

    static byte[] confirm(byte[] paused, String reservation) {
        if (reservation == null || !isPaused(paused)) return null;
        ByteBuffer input = ByteBuffer.wrap(paused, 2, HEADER - 2);
        UUID id = new UUID(input.getLong(), input.getLong());
        return id.toString().equals(reservation)
                ? Arrays.copyOfRange(paused, HEADER, paused.length) : null;
    }
}
