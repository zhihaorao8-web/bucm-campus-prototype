import cn.bucm.campus_schedule.update.UpdateManifestVerifier;
import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.nio.charset.StandardCharsets;
import java.util.Base64;

public class SignatureProbe {
    public static void main(String[] args) throws Exception {
        BufferedReader in = new BufferedReader(new InputStreamReader(System.in, StandardCharsets.US_ASCII));
        String key = in.readLine();
        byte[] payload = Base64.getDecoder().decode(in.readLine());
        byte[] sig = Base64.getDecoder().decode(in.readLine());
        if (!UpdateManifestVerifier.verify(key, payload, sig)) throw new AssertionError("signature");
        if (UpdateManifestVerifier.verify("invalid", payload, sig)) throw new AssertionError("key");
        payload[1] ^= 1;
        if (UpdateManifestVerifier.verify(key, payload, sig)) throw new AssertionError("changed payload");
        payload[1] ^= 1;
        sig[sig.length - 1] ^= 1;
        if (UpdateManifestVerifier.verify(key, payload, sig)) throw new AssertionError("changed signature");
    }
}
