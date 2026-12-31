package cn.bucm.campus_schedule;

import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;
import java.util.UUID;

/** Host-only persistence regression. No Android runtime, account, key or network. */
public final class CredentialRecoveryTest {
    public static void main(String[] args) throws Exception {
        Path file = Files.createTempFile("synthetic-recovery-", ".bin");
        try {
            byte[] legacy = new byte[64];
            legacy[0] = 1;
            legacy[1] = 12;
            Files.write(file, legacy);
            if (!Arrays.equals(legacy, CredentialRecovery.binding(legacy))
                    || CredentialRecovery.binding(null) != null
                    || CredentialRecovery.binding(new byte[64]) != null) {
                throw new AssertionError("Incorrect teaching grant binding");
            }
            UUID previous = UUID.randomUUID();
            for (int cycle = 0; cycle < 3; ++cycle) {
                UUID current = UUID.randomUUID();
                byte[] paused = CredentialRecovery.pause(Files.readAllBytes(file), current);
                if (!Arrays.equals(legacy, CredentialRecovery.binding(paused))
                        || CredentialRecovery.binding(Arrays.copyOf(paused, 18)) != null) {
                    throw new AssertionError("Reservation changed the teaching grant binding");
                }
                // A nominally successful write that left the old base file in place.
                try {
                    CredentialRecovery.verifyWrite(paused, Files.readAllBytes(file));
                    throw new AssertionError("Ignored write accepted");
                } catch (IOException expected) {
                    // Must stop before returning credentials.
                }
                Files.write(file, paused);
                CredentialRecovery.verifyWrite(paused, Files.readAllBytes(file));
                // Fresh read without any process-local generation or counter.
                try {
                    CredentialRecovery.pause(Files.readAllBytes(file), UUID.randomUUID());
                    throw new AssertionError("Repeated take after restart");
                } catch (IOException expected) {
                    // A failed/unknown dispatch stays paused.
                }
                if (CredentialRecovery.confirm(Files.readAllBytes(file), previous.toString()) != null) {
                    throw new AssertionError("Late result unlocked another attempt");
                }
                byte[] ready = CredentialRecovery.confirm(Files.readAllBytes(file), current.toString());
                if (!Arrays.equals(legacy, ready)) throw new AssertionError("Ciphertext changed");
                Files.write(file, ready);
                if (CredentialRecovery.confirm(Files.readAllBytes(file), current.toString()) != null) {
                    throw new AssertionError("Duplicate confirmation accepted");
                }
                previous = current;
            }
            UUID old = UUID.randomUUID();
            Files.write(file, CredentialRecovery.pause(legacy, old));
            byte[] replacement = legacy.clone();
            replacement[32] = 1;
            Files.write(file, CredentialRecovery.pause(replacement, UUID.randomUUID()));
            if (CredentialRecovery.confirm(Files.readAllBytes(file), old.toString()) != null) {
                throw new AssertionError("Late confirmation unlocked replacement");
            }
            verifyStructureValidation();
            System.out.println("CredentialRecoveryTest passed");
        } finally {
            Files.deleteIfExists(file);
        }
    }

    private static byte[] wrapPaused(byte[] inner, UUID id) {
        return ByteBuffer.allocate(18 + inner.length)
                .put((byte) 2).put((byte) 0)
                .putLong(id.getMostSignificantBits()).putLong(id.getLeastSignificantBits())
                .put(inner).array();
    }

    private static void assertRejected(byte[] candidate, String label) {
        try {
            CredentialRecovery.pause(candidate, UUID.randomUUID());
            throw new AssertionError("pause accepted invalid record: " + label);
        } catch (IOException expected) {
            // Expected rejection.
        }
        UUID id = UUID.randomUUID();
        if (CredentialRecovery.confirm(wrapPaused(candidate, id), id.toString()) != null) {
            throw new AssertionError("confirm accepted invalid record: " + label);
        }
    }

    private static void assertAccepted(byte[] candidate, String label) throws IOException {
        UUID id = UUID.randomUUID();
        byte[] paused = CredentialRecovery.pause(candidate, id);
        byte[] restored = CredentialRecovery.confirm(paused, id.toString());
        if (!Arrays.equals(candidate, restored)) {
            throw new AssertionError("round-trip mismatch: " + label);
        }
    }

    private static void verifyStructureValidation() throws IOException {
        byte[] ivZero = new byte[46];
        ivZero[0] = CredentialRecovery.READY;
        ivZero[1] = 0;
        assertRejected(ivZero, "ivLength=0");

        byte[] ivTooLong = new byte[64];
        ivTooLong[0] = CredentialRecovery.READY;
        ivTooLong[1] = 33;
        assertRejected(ivTooLong, "ivLength=33");

        byte[] ivMaxByte = new byte[300];
        ivMaxByte[0] = CredentialRecovery.READY;
        ivMaxByte[1] = (byte) 0xFF;
        assertRejected(ivMaxByte, "ivLength=255");

        byte[] shortMin = new byte[18];
        shortMin[0] = CredentialRecovery.READY;
        shortMin[1] = 1;
        assertRejected(shortMin, "length=18");

        byte[] shortIv12 = new byte[30];
        shortIv12[0] = CredentialRecovery.READY;
        shortIv12[1] = 12;
        assertRejected(shortIv12, "ivLength=12,length=30");

        byte[] validMin = new byte[31];
        validMin[0] = CredentialRecovery.READY;
        validMin[1] = 12;
        validMin[30] = 7;
        assertAccepted(validMin, "ivLength=12,length=31");

        byte[] tooLarge = new byte[CredentialRecovery.MAX_READY_BYTES + 1];
        tooLarge[0] = CredentialRecovery.READY;
        tooLarge[1] = 12;
        assertRejected(tooLarge, "length=MAX_READY_BYTES+1");

        byte[] validMax = new byte[CredentialRecovery.MAX_READY_BYTES];
        validMax[0] = CredentialRecovery.READY;
        validMax[1] = 12;
        validMax[validMax.length - 1] = 9;
        assertAccepted(validMax, "length=MAX_READY_BYTES");

        byte[] badVersionZero = new byte[46];
        badVersionZero[0] = 0;
        badVersionZero[1] = 12;
        assertRejected(badVersionZero, "version=0");

        byte[] badVersionTwo = new byte[46];
        badVersionTwo[0] = 2;
        badVersionTwo[1] = 12;
        assertRejected(badVersionTwo, "version=2");

        UUID flagId = UUID.randomUUID();
        byte[] badFlag = CredentialRecovery.pause(validMin, flagId);
        badFlag[1] = 1;
        if (CredentialRecovery.confirm(badFlag, flagId.toString()) != null) {
            throw new AssertionError("confirm accepted non-zero outer flag");
        }
    }
}
