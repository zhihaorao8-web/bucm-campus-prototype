package cn.bucm.campus_schedule;

import java.net.URI;
import java.net.URLDecoder;
import java.util.Locale;

/** Debug-only. A user gesture can open instructions once. No take/launch.jsp. */
final class LiveNavigation {
    static final String BB = "https://bb.bucm.edu.cn";
    static final String ENTRY = BB + "/webapps/bb-sso-BBLEARN/index.jsp";
    static final String FIXTURE = "https://practice.invalid/catalog";
    enum Kind { BLOCK, AUTH, SCHOOL, CATALOG, LINK, RULES }

    static Kind classify(String url) {
        try {
            URI u = URI.create(url);
            String authority = u.getRawAuthority();
            if (!"https".equals(u.getScheme()) || authority == null || u.getHost() == null
                    || !(authority.equals(u.getHost()) || authority.equals(u.getHost()+":443"))
                    || !u.getPath().equals(u.getRawPath()) || u.getPath().contains("//")
                    || !u.normalize().equals(u)) return Kind.BLOCK;
            String path = u.getPath();
            boolean cas = "cas.bucm.edu.cn".equals(u.getHost());
            if (!cas && !"bb.bucm.edu.cn".equals(u.getHost())) return Kind.BLOCK;
            boolean service = false;
            if (u.getRawQuery() != null) {
                for (String pair : u.getRawQuery().split("&")) {
                    String[] kv = pair.split("=", 2);
                    String key = URLDecoder.decode(kv[0], "UTF-8").toLowerCase(Locale.ROOT);
                    String value = kv.length == 2 ? URLDecoder.decode(kv[1], "UTF-8") : "";
                    if (cas && key.equals("service")) {
                        if (service || !ENTRY.equals(value)) return Kind.BLOCK;
                        service = true;
                    }
                    if (key.matches("action|operation|cmd|method") &&
                            value.matches("(?i)(start|begin|resume|continue|take|submit|save|launch)(test|attempt|assessment|answer)?s?"))
                        return Kind.BLOCK;
                }
            }
            if (cas) return path.matches("/cas/login/?") && !service ? Kind.BLOCK : Kind.AUTH;
            if (path.equals("/webapps/blackboard/content/listContent.jsp")) return Kind.CATALOG;
            if (path.equals("/webapps/blackboard/content/launchAssessment.jsp")) return Kind.LINK;
            if (path.equals("/webapps/assessment/take/launchAssessment.jsp")) return Kind.RULES;
            String lower = path.toLowerCase(Locale.ROOT);
            return lower.contains("launchassessment") || lower.contains("/assessment/")
                    ? Kind.BLOCK : Kind.SCHOOL;
        } catch (Exception invalid) {
            return Kind.BLOCK;
        }
    }

    private boolean armed, sent, redirected;
    synchronized boolean allow(Kind from, Kind to, boolean main, String method,
                               boolean override, boolean gesture, boolean redirect) {
        if (to == Kind.BLOCK) return false;
        boolean get = "GET".equals(method);
        if (to == Kind.LINK) {
            if (!main || !get || sent || redirect) return false;
            if (override) {
                if (armed || from != Kind.CATALOG || !gesture) return false;
                armed = true;
            } else {
                if (!armed) return false;
                sent = true;
            }
            return true;
        }
        if (to == Kind.RULES) {
            if (!main || !get || !sent || !override || !redirect || redirected) return false;
            redirected = true;
            return true;
        }
        if (armed && main) return false;
        return get || (!armed && "POST".equals(method) &&
                (to == Kind.AUTH || to == Kind.SCHOOL));
    }

    synchronized boolean arrived(Kind kind) {
        if (kind == Kind.BLOCK) return false;
        if (kind == Kind.RULES || kind == Kind.LINK) return sent;
        return !armed;
    }
}
