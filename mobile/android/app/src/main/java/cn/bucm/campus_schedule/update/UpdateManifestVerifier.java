package cn.bucm.campus_schedule.update;

import java.security.AlgorithmParameters;
import java.security.GeneralSecurityException;
import java.security.KeyFactory;
import java.security.Signature;
import java.security.interfaces.ECPublicKey;
import java.security.spec.ECGenParameterSpec;
import java.security.spec.ECParameterSpec;
import java.security.spec.X509EncodedKeySpec;
import java.util.Base64;

/** JCA primitive only. The Flutter adapter resolves the pinned SPKI by environment and key ID. */
public final class UpdateManifestVerifier {
    private UpdateManifestVerifier() {}

    private static ECPublicKey parseKey(String spki) {
        if (spki == null || spki.length() > 256) return null;
        try {
            ECPublicKey key = (ECPublicKey) KeyFactory.getInstance("EC")
                    .generatePublic(new X509EncodedKeySpec(Base64.getDecoder().decode(spki)));
            AlgorithmParameters params = AlgorithmParameters.getInstance("EC");
            params.init(new ECGenParameterSpec("secp256r1"));
            ECParameterSpec expected = params.getParameterSpec(ECParameterSpec.class);
            ECParameterSpec actual = key.getParams();
            if (!expected.getCurve().equals(actual.getCurve())
                    || !expected.getGenerator().equals(actual.getGenerator())
                    || !expected.getOrder().equals(actual.getOrder())
                    || expected.getCofactor() != actual.getCofactor()
                    || !Base64.getEncoder().encodeToString(key.getEncoded()).equals(spki)) return null;
            return key;
        } catch (GeneralSecurityException | RuntimeException invalid) {
            return null;
        }
    }

    public static boolean validKey(String spki) {
        return parseKey(spki) != null;
    }

    public static boolean verify(String spki, byte[] payload, byte[] signature) {
        if (payload == null || payload.length == 0 || payload.length > 65536
                || signature == null || signature.length < 8 || signature.length > 72) return false;
        try {
            ECPublicKey key = parseKey(spki);
            if (key == null) return false;
            Signature verifier = Signature.getInstance("SHA256withECDSA");
            verifier.initVerify(key);
            verifier.update(payload);
            return verifier.verify(signature);
        } catch (GeneralSecurityException | RuntimeException invalid) {
            return false;
        }
    }
}
