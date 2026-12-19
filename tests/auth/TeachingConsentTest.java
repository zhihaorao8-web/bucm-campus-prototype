package cn.bucm.campus_schedule;

import java.util.Arrays;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;

/** Run by test_teaching_consent.py with random keys and synthetic envelopes. */
public final class TeachingConsentTest {
    private static void check(boolean ok) {
        if (!ok) throw new AssertionError("Teaching authorization check failed");
    }

    public static void main(String[] args) throws Exception {
        String entry = "https://cas.bucm.edu.cn/cas/login?service=https%3A%2F%2Fjw.bucm.edu.cn%2F";
        for (String purpose : new String[]{"exam", "grade", "fitness"}) {
            check(TeachingConsent.allows(entry, purpose));
        }
        for (String purpose : new String[]{null, "", "teaching", "schedule", "vpn", "login"}) {
            check(!TeachingConsent.allows(entry, purpose));
        }
        for (String url : new String[]{null, entry + "&service=x", entry + "other",
                entry.replace("https:", "http:"), entry.replace("jw.", "other."),
                entry.replace("cas.", "different."), entry + "#fragment"}) {
            check(!TeachingConsent.allows(url, "exam"));
        }
        KeyGenerator generator = KeyGenerator.getInstance("AES");
        generator.init(256);
        SecretKey key = generator.generateKey();
        byte[] envelope = {1, 2, 3};
        check(!TeachingConsent.valid(key, envelope, null));
        byte[] grant = TeachingConsent.issue(key, envelope);
        check(TeachingConsent.valid(key, envelope, grant));
        check(!TeachingConsent.valid(key, new byte[]{1, 2, 4}, grant));
        check(!TeachingConsent.valid(generator.generateKey(), envelope, grant));
        check(!TeachingConsent.valid(key, envelope, Arrays.copyOf(grant, grant.length - 1)));
        grant[grant.length - 1] ^= 1;
        check(!TeachingConsent.valid(key, envelope, grant));
        System.out.println("Teaching consent binding and scope checks passed");
    }
}
