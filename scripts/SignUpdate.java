import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.AlgorithmParameters;
import java.security.KeyStore;
import java.security.PrivateKey;
import java.security.Signature;
import java.security.interfaces.ECPublicKey;
import java.security.spec.ECGenParameterSpec;
import java.security.spec.ECParameterSpec;
import java.util.Arrays;
import java.util.Base64;

/** Offline helper for generate_update_manifest.py. No password in argv or environment. */
final class SignUpdate {
    public static void main(String[] args) throws Exception {
        var input = new BufferedReader(new InputStreamReader(System.in, StandardCharsets.UTF_8));
        char[] password = input.readLine().toCharArray();
        try {
            KeyStore store = KeyStore.getInstance("PKCS12");
            try (var stream = Files.newInputStream(Path.of(args[0]))) {
                store.load(stream, password);
            }
            var key = (PrivateKey) store.getKey(args[1], password);
            var pub = (ECPublicKey) store.getCertificate(args[1]).getPublicKey();
            var params = AlgorithmParameters.getInstance("EC");
            params.init(new ECGenParameterSpec("secp256r1"));
            if (!params.getParameterSpec(ECParameterSpec.class).getOrder().equals(pub.getParams().getOrder())) {
                throw new IllegalArgumentException("Expected P-256");
            }
            byte[] payload = Base64.getDecoder().decode(input.readLine());
            var signature = Signature.getInstance("SHA256withECDSA");
            signature.initSign(key);
            signature.update(payload);
            byte[] signed = signature.sign();
            signature.initVerify(pub);
            signature.update(payload);
            if (!signature.verify(signed)) throw new IllegalStateException("Key mismatch");
            System.out.println(Base64.getEncoder().encodeToString(pub.getEncoded()));
            System.out.println(Base64.getEncoder().encodeToString(signed));
        } finally {
            Arrays.fill(password, '\0');
        }
    }
}
