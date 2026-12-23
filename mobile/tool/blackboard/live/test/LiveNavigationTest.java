package cn.bucm.campus_schedule;

import static cn.bucm.campus_schedule.BlackboardNavigation.*;
import static cn.bucm.campus_schedule.BlackboardNavigation.Kind.*;

/** Pure JVM, synthetic URLs only. Run with -ea. */
public final class LiveNavigationTest {
    public static void main(String[] args) {
        String cas = "https://cas.bucm.edu.cn/cas/login?service=" + ENTRY;
        assert classify(cas) == AUTH;
        assert classify(cas + "&service=" + ENTRY) == BLOCK;
        assert classify("https://cas.bucm.edu.cn/cas/login") == BLOCK;
        assert classify(ENTRY) == SCHOOL;
        assert classify(BB + "/webapps/blackboard/content/listContent.jsp") == CATALOG;
        assert classify(BB + "/webapps/blackboard/content/launchAssessment.jsp") == LINK;
        assert classify(BB + "/webapps/assessment/take/launchAssessment.jsp") == RULES;
        for (String s : new String[] {"http://bb.bucm.edu.cn/", BB + ":444/",
                BB + ".invalid/", BB + "@invalid.example/", BB + "/%2e%2e/",
                BB + "/webapps/assessment/take/launch.jsp", BB + "/a?cmd=submit",
                BB + "/webapps/assessment;other/take/launch.jsp", BB + "/a?%61ction=%73tart", BB + "/a?method=saveAnswers",
                BB + "/webapps/assessment/take/launchAssessment.jsp?action=continue"}) {
            assert classify(s) == BLOCK;
        }
        BlackboardNavigation p = new BlackboardNavigation();
        assert !p.arrived(RULES);
        assert !p.allow(CATALOG, LINK, false, "GET", true, true, false);
        assert !p.allow(CATALOG, LINK, true, "POST", true, true, false);
        assert !p.allow(CATALOG, LINK, true, "GET", true, false, false);
        assert !p.allow(CATALOG, LINK, true, "GET", true, true, true);
        assert !p.allow(SCHOOL, LINK, true, "GET", true, true, false);
        assert !p.allow(CATALOG, LINK, true, "GET", false, false, false);
        assert p.allow(CATALOG, LINK, true, "GET", true, true, false);
        assert !p.allow(CATALOG, LINK, true, "GET", true, true, false);
        assert p.allow(BLOCK, LINK, true, "GET", false, false, false);
        assert !p.allow(BLOCK, LINK, true, "GET", false, false, false);
        assert p.allow(LINK, RULES, true, "GET", true, false, true);
        assert !p.allow(LINK, RULES, true, "GET", true, false, true);
        assert p.arrived(RULES);
        assert !p.arrived(SCHOOL);
        for (Kind k : Kind.values()) {
            assert !p.allow(RULES, k, true, "GET", true, true, false);
            assert !p.allow(RULES, k, true, "POST", false, true, false);
            assert !p.allow(RULES, k, false, "POST", false, false, false);
        }
        if (!LiveNavigationTest.class.desiredAssertionStatus()) throw new AssertionError("use -ea");
        System.out.println("LiveNavigation checks passed");
    }
}
