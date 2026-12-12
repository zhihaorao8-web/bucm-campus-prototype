import cn.bucm.campus_schedule.update.UpdateManifestVerifier;
import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.nio.charset.StandardCharsets;
import java.util.Base64;

/** Check a publisher's envelope using the same verifier as the Android app. */
public final class VerifyUpdate {
    public static void main(String[] args) throws Exception {
        BufferedReader in = new BufferedReader(new InputStreamReader(System.in, StandardCharsets.US_ASCII));
        String publicKey = in.readLine();
        byte[] payload = Base64.getDecoder().decode(in.readLine());
        byte[] signature = Base64.getDecoder().decode(in.readLine());
        if (!UpdateManifestVerifier.verify(publicKey, payload, signature)) {
            throw new IllegalArgumentException("Signature mismatch");
        }
    }
}
