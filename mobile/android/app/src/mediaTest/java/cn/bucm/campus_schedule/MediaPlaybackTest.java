package cn.bucm.campus_schedule;

import android.content.Context;
import android.content.Intent;
import android.media.AudioManager;
import android.media.AudioFocusRequest;
import android.os.SystemClock;
import android.view.WindowManager;
import androidx.media3.common.Player;
import androidx.media3.common.PlaybackException;
import cn.bucm.campusprobe.ClassroomMediaTransport;
import androidx.media3.common.C;
import androidx.media3.common.TrackSelectionParameters;
import androidx.media3.common.Tracks;
import androidx.media3.datasource.AssetDataSource;
import androidx.media3.datasource.DataSource;
import androidx.media3.datasource.ResolvingDataSource;
import androidx.test.core.app.ActivityScenario;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import androidx.test.platform.app.InstrumentationRegistry;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;
import org.json.*;
import org.junit.*;
import org.junit.runner.RunWith;
import static org.junit.Assert.*;
import java.io.*;
import java.security.MessageDigest;
import java.util.*;
import java.util.concurrent.*;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;

/** Real Media3 H264/AAC decoding, from generated assets in this test APK only. */
@RunWith(AndroidJUnit4.class)
public class MediaPlaybackTest {
    ActivityScenario<MainActivity> scenario;
    MainActivity activity;
    ClassroomPlayerGroup group;
    private ClassroomLiveUpdates updates;
    private final LiveObserver observer=new LiveObserver();
    Context assets;
    final Set<String> rendered=new HashSet<>();

    protected <T> T main(Callable<T> work) throws Exception {
        FutureTask<T> task=new FutureTask<>(work);
        InstrumentationRegistry.getInstrumentation().runOnMainSync(task);
        return task.get(10,TimeUnit.SECONDS);
    }
    protected void await(String stage,Callable<Boolean> condition) throws Exception {
        long end=SystemClock.uptimeMillis()+20000;
        while(SystemClock.uptimeMillis()<end) {
            if(main(()->{
                // In event-driven tests the assertion loop must not drive Media3.
                if(updates==null)group.snapshot();
                else assertNull(observer.error);
                return condition.call();
            }))return;
            SystemClock.sleep(100);
        }
        fail("Timed out during synthetic media stage: "+stage);
    }

    private final class LiveObserver implements MethodChannel.Result {
        Map<?,?> state;
        String error;
        int deliveries;
        @Override public void success(Object result) {
            Map<?,?> next=(Map<?,?>)result;
            assertTrue((Long)next.get("liveRevision")>(Long)state.get("liveRevision"));
            deliveries++;
            state=next;
            if(!Boolean.TRUE.equals(next.get("ended"))&&next.get("error")==null)updates.watch(this);
        }
        @Override public void error(String code,String message,Object details){error=code;}
        @Override public void notImplemented(){fail("Missing live observation");}
    }
    private void observeLive() throws Exception {
        main(()->{
            updates=new ClassroomLiveUpdates(new android.os.Handler(activity.getMainLooper()),group);
            group.play();
            observer.state=updates.snapshot();
            assertEquals(true,observer.state.get("liveUpdates"));
            updates.watch(observer);
            return null;
        });
    }
    private void observeFrames() {
        for(ClassroomPlayerGroup.Stream stream:group.streams.values()) {
            rendered.remove(stream.kind);
            stream.player.addListener(new Player.Listener(){
                @Override public void onRenderedFirstFrame(){rendered.add(stream.kind);}
            });
        }
    }
    protected void create(String playlist) throws Exception {
        create(playlist,playlist);
    }
    private void create(String ppt,String teacher) throws Exception {
        create(ppt,teacher,()->new AssetDataSource(assets),false);
    }

    private void create(String ppt,String teacher,DataSource.Factory factory,boolean live) throws Exception {
        main(()->{
            Map<String,String> sources=new LinkedHashMap<>();
            sources.put("ppt",ppt);sources.put("teacher",teacher);sources.put("student",teacher);
            java.lang.reflect.Method accessor=FlutterActivity.class.getDeclaredMethod("getFlutterEngine");
            accessor.setAccessible(true);
            FlutterEngine engine=(FlutterEngine)accessor.invoke(activity);
            group=new ClassroomPlayerGroup(activity,engine.getRenderer(),sources,"SYNTHETIC WATERMARK",factory,live);
            observeFrames();return null;
        });
    }
    protected boolean ready() {
        for(ClassroomPlayerGroup.Stream stream:group.streams.values())if(stream.player.getPlaybackState()!=Player.STATE_READY)return false;
        return !group.streams.isEmpty()&&group.error==null;
    }
    private void assertSingleAudio() {
        int audible=0;
        for(ClassroomPlayerGroup.Stream stream:group.streams.values())if(stream.player.getVolume()>0)audible++;
        for(ClassroomPlayerGroup.Stream stream:group.streams.values())assertEquals(stream!=group.master(),stream.player.getTrackSelectionParameters().disabledTrackTypes.contains(C.TRACK_TYPE_AUDIO));
        assertEquals(1,audible);
        assertEquals(1f,group.master().player.getVolume(),0);
    }
    private void assertNear(long position) {
        for(ClassroomPlayerGroup.Stream stream:group.streams.values())assertTrue("Unified seek drift",Math.abs(stream.player.getCurrentPosition()-position)<500);
    }

    @Before public void setUp() throws Exception {
        Context target=InstrumentationRegistry.getInstrumentation().getTargetContext();
        assertEquals("cn.bucm.campus_schedule.mediatest",target.getPackageName());
        assets=InstrumentationRegistry.getInstrumentation().getContext();
        JSONObject manifest=new JSONObject(new String(read("fixture.json"),java.nio.charset.StandardCharsets.UTF_8));
        assertTrue(manifest.getBoolean("synthetic"));assertEquals(1,manifest.getInt("schema"));
        JSONArray files=manifest.getJSONArray("files");assertTrue(files.length()>2);
        for(int i=0;i<files.length();i++) {
            JSONObject item=files.getJSONObject(i);String name=item.getString("file");
            assertTrue(Arrays.asList("index.m3u8","short.m3u8","hd.m3u8","adaptive.m3u8",
                    "live-start.m3u8","live-end.m3u8","live-sync.m3u8").contains(name)
                    ||name.matches("(?:hd-)?segment-\\d{3}\\.ts"));
            StringBuilder digest=new StringBuilder();
            for(byte b:MessageDigest.getInstance("SHA-256").digest(read(name)))digest.append(String.format(Locale.ROOT,"%02x",b&255));
            assertEquals(item.getString("sha256"),digest.toString());
        }
        scenario=ActivityScenario.launch(new Intent(target,MainActivity.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        scenario.onActivity(value->activity=value);
    }
    private byte[] read(String name) throws Exception {
        try(InputStream in=assets.getAssets().open(name);ByteArrayOutputStream out=new ByteArrayOutputStream()) {
            byte[] bytes=new byte[8192];int count;while((count=in.read(bytes))!=-1)out.write(bytes,0,count);return out.toByteArray();
        }
    }
    @After public void tearDown() throws Exception {
        if(updates!=null)main(()->{updates.close(false);return null;});
        if(group!=null)main(()->{group.close();return null;});
        if(scenario!=null)scenario.close();
    }

    @Test public void decodePauseUnifiedSeekSpeedAndAudio() throws Exception {
        create("asset:///index.m3u8");
        await("both decoders and first frames",()->ready()&&rendered.containsAll(Arrays.asList("ppt","teacher")));
        main(()->{assertTrue(group.duration()>=59000&&group.duration()<=61000);assertSingleAudio();group.play();return null;});
        await("advancing",()->group.master().player.getCurrentPosition()>1000);
        long paused=main(()->{group.pause();assertFalse(group.want);return group.master().player.getCurrentPosition();});
        SystemClock.sleep(400);
        main(()->{assertNear(paused);assertEquals(0,activity.getWindow().getAttributes().flags&WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);group.seek(20000);return null;});
        await("unified middle seek",()->ready()&&Math.abs(group.master().player.getCurrentPosition()-20000)<500);
        main(()->{assertNear(20000);group.setSpeed(1.5f);for(ClassroomPlayerGroup.Stream stream:group.streams.values())assertEquals(1.5f,stream.player.getPlaybackParameters().speed,0);group.play();return null;});
        await("after speed change",()->group.master().player.getCurrentPosition()>21000);
        main(()->{group.pause();group.seek(-1000);return null;});
        await("zero clamp",()->ready()&&group.master().player.getCurrentPosition()<500);
        main(()->{assertNear(0);group.seek(Long.MAX_VALUE);return null;});
        // A paused HLS seek can settle on duration-1ms in READY; it does not
        // assert STATE_ENDED until playback reaches the end of the timeline.
        await("paused end clamp",()->ready()&&Math.abs(group.master().player.getCurrentPosition()-group.duration())<500);
        main(()->{assertFalse(group.want);assertNear(group.duration());group.play();return null;});
        await("natural end",()->group.ended());
        main(()->{assertFalse(group.want);group.play();return null;});
        await("restart after end",()->ready()&&group.want&&group.master().player.getCurrentPosition()>300&&group.master().player.getCurrentPosition()<3000);
    }

    @Test public void layoutKeepsPositionAndReleasesDroppedDecoders() throws Exception {
        create("asset:///index.m3u8");
        await("initial layout",this::ready);
        main(()->{
            assertVideoRole(group.streams.get("ppt"),false);
            assertVideoRole(group.streams.get("teacher"),true);
            return null;
        });
        main(()->{group.seek(12000);return null;});
        await("saved position",()->ready()&&Math.abs(group.master().player.getCurrentPosition()-12000)<500);
        ClassroomPlayerGroup.Stream dropped=main(()->{ClassroomPlayerGroup.Stream old=group.streams.get("teacher");group.layout("ppt",null);return old;});
        main(()->{assertEquals(Player.STATE_IDLE,dropped.player.getPlaybackState());assertEquals(1,group.streams.size());assertSingleAudio();group.layout("student","teacher");observeFrames();return null;});
        await("restored and switched layout",()->ready()&&rendered.containsAll(Arrays.asList("student","teacher")));
        main(()->{
            assertNear(12000);assertSingleAudio();
            ClassroomPlayerGroup.Stream teacher=group.streams.get("teacher"),student=group.streams.get("student");
            assertVideoRole(student,false);assertVideoRole(teacher,true);
            group.layout("teacher","student");assertSame(teacher,group.streams.get("teacher"));assertSame(student,group.streams.get("student"));assertSingleAudio();
            assertVideoRole(teacher,false);assertVideoRole(student,true);
            try{group.layout("teacher","teacher");fail("Duplicate layout accepted");}catch(IllegalArgumentException expected){}
            group.close();assertTrue(group.streams.isEmpty());assertTrue(group.urls.isEmpty());
            assertEquals(Player.STATE_IDLE,teacher.player.getPlaybackState());assertEquals(Player.STATE_IDLE,student.player.getPlaybackState());return null;
        });
    }

    private void assertVideoRole(ClassroomPlayerGroup.Stream stream,boolean small) {
        TrackSelectionParameters params=stream.player.getTrackSelectionParameters();
        assertEquals(small?640:Integer.MAX_VALUE,params.maxVideoWidth);
        assertEquals(small?360:Integer.MAX_VALUE,params.maxVideoHeight);
        assertEquals(small?1_200_000:Integer.MAX_VALUE,params.maxVideoBitrate);
        if(small) {
            assertTrue(stream.surface.getWidth()<=640);
            assertTrue(stream.surface.getHeight()<=360);
        }
    }

    @Test public void decodedVideoTracksFollowMainAndSmallRoles() throws Exception {
        create("asset:///adaptive.m3u8");
        main(()->{
            // Select the highest eligible rendition so the test is independent of
            // Media3's bandwidth estimate for an asset-backed, offline stream.
            for(ClassroomPlayerGroup.Stream stream:group.streams.values()) {
                stream.player.setTrackSelectionParameters(stream.player.getTrackSelectionParameters().buildUpon()
                        .setForceHighestSupportedBitrate(true).build());
            }
            group.play();
            return null;
        });
        await("main decodes HD and small decodes SD",()->ready()&&decodedWidth("ppt")==960&&decodedWidth("teacher")==160);
        main(()->{group.layout("teacher","ppt");return null;});
        // The demoted renderer may still decode already-buffered HD samples.
        // Verify the next selection, plus the promotion's actual decoder output.
        await("promoted teacher regains HD",()->ready()&&decodedWidth("teacher")==960&&selectedWidth("ppt",160));
        main(()->{
            assertSingleAudio();
            assertVideoRole(group.streams.get("teacher"),false);
            assertVideoRole(group.streams.get("ppt"),true);
            group.close();
            return null;
        });

        create("asset:///index.m3u8","asset:///hd.m3u8");
        main(()->{group.play();return null;});
        await("small falls back when only HD exists",()->ready()&&decodedWidth("teacher")==960
                &&rendered.containsAll(Arrays.asList("ppt","teacher")));
        main(()->{assertVideoRole(group.streams.get("teacher"),true);return null;});
    }

    private int decodedWidth(String kind) {
        return group.streams.get(kind).player.getVideoSize().width;
    }

    private boolean selectedWidth(String kind,int width) {
        for(Tracks.Group tracks:group.streams.get(kind).player.getCurrentTracks().getGroups()) {
            if(tracks.getType()!=C.TRACK_TYPE_VIDEO)continue;
            for(int i=0;i<tracks.length;i++) {
                if(tracks.isTrackSelected(i)&&tracks.getTrackFormat(i).width==width)return true;
            }
        }
        return false;
    }

    @Test public void missingLocalAssetReportsErrorAndStops() throws Exception {
        create("asset:///missing-synthetic.m3u8");
        main(()->{group.play();return null;});
        await("asset failure",()->group.error!=null);
        main(()->{
            assertEquals("PLAYBACK",group.error);assertFalse(group.want);
            group.play();
            assertFalse("late play cannot revive a failed group",group.want);
            for(ClassroomPlayerGroup.Stream stream:group.streams.values())assertFalse(stream.player.getPlayWhenReady());
            return null;
        });
    }

    private static final String LIVE="asset:///live-start.m3u8";

    private void startLive(String ppt,String teacher) throws Exception {
        create(ppt,teacher,()->new AssetDataSource(assets),true);
        main(()->{group.play();return null;});
    }

    private static PlaybackException transportError(String code) {
        return new PlaybackException("Synthetic transport",new ClassroomMediaTransport.Failure(code),
                PlaybackException.ERROR_CODE_IO_UNSPECIFIED);
    }

    @Test public void livePromotesSmallOnMainFailureAndRejectsStaleLayout() throws Exception {
        create("asset:///missing.m3u8",LIVE,()->new AssetDataSource(assets),true);
        observeLive();
        await("teacher promoted",()->group.streams.size()==1&&Boolean.TRUE.equals(observer.state.get("playing")));
        main(()->{
            assertEquals("teacher",observer.state.get("main"));assertNull(observer.state.get("small"));
            ClassroomPlayerGroup.Stream teacher=group.streams.get("teacher");
            assertNotNull(teacher);assertTrue(teacher.firstFrame);
            assertEquals("teacher",group.main);assertNull(group.small);
            assertFalse(group.urls.containsKey("ppt"));assertTrue(group.urls.containsKey("student"));
            group.layout("ppt","teacher");
            assertSame(teacher,group.master());assertEquals(1,group.streams.size());
            assertNull(group.error);assertSingleAudio();
            return null;
        });
    }

    @Test public void liveContinuesWhenOnlySmallEnds() throws Exception {
        startLive(LIVE,"asset:///live-end.m3u8");
        await("two live views",()->ready()&&rendered.size()==2);
        ClassroomPlayerGroup.Stream ppt=main(()->{
            Player small=group.streams.get("teacher").player;
            small.seekTo(small.getDuration()-250);
            return group.streams.get("ppt");
        });
        await("audio handed to PPT",()->group.small==null&&Boolean.TRUE.equals(group.snapshot().get("playing")));
        main(()->{
            assertSame(ppt,group.master());assertSingleAudio();
            assertFalse(group.ended());assertTrue(group.want);assertFalse(group.urls.containsKey("teacher"));
            return null;
        });
    }

    @Test public void liveRetriesOnlyFailedFeedOncePerRole() throws Exception {
        startLive(LIVE,LIVE);
        await("both live decoders",()->ready()&&rendered.size()==2);
        for(String role:Arrays.asList("teacher","ppt")) {
            main(()->{
                ClassroomPlayerGroup.Stream failed=group.streams.get(role);
                // Simulate the idle player and error notification from Media3.
                failed.player.stop();
                failed.onPlayerError(transportError("NETWORK"));
                group.snapshot();
                assertTrue(failed.reconnecting);
                if(group.streams.size()==2) {
                    assertSame("brief retry keeps audio ownership",failed,group.master());
                    assertTrue("unaffected decoder retained its frame",group.streams.get("ppt").firstFrame);
                    assertSingleAudio();
                }
                return null;
            });
            await("recovered "+role,()->ready()&&!group.streams.get(role).reconnecting&&
                    Boolean.TRUE.equals(group.snapshot().get("playing")));
            main(()->{
                ClassroomPlayerGroup.Stream failed=group.streams.get(role);
                assertSame(failed,group.master());assertSingleAudio();
                failed.onPlayerError(transportError("NETWORK"));
                group.snapshot();
                if(role.equals("teacher")) {
                    assertNull(group.error);assertNull(group.small);assertTrue(group.want);
                    assertFalse(group.urls.containsKey(role));assertSingleAudio();
                    failed.onPlayerError(transportError("CERTIFICATE"));
                    assertNull(group.error);
                } else {
                    assertEquals("NETWORK",group.error);assertFalse(group.want);
                    assertFalse((Boolean)group.snapshot().get("recovering"));
                }
                return null;
            });
            if(role.equals("teacher"))await("remaining feed",()->ready()&&group.master().player.isPlaying());
        }
    }

    @Test public void liveSlowTeacherDoesNotBlockMainAndReclaimsAudio() throws Exception {
        CountDownLatch gate=new CountDownLatch(1);
        DataSource.Factory factory=()->new ResolvingDataSource(new AssetDataSource(assets),spec->{
            if(!"/teacher.m3u8".equals(spec.uri.getPath()))return spec;
            try {
                if(!gate.await(12,TimeUnit.SECONDS))throw new IOException("Synthetic gate timed out");
            } catch(InterruptedException interrupted) {
                Thread.currentThread().interrupt();
                throw new InterruptedIOException();
            }
            return spec.withUri(android.net.Uri.parse(LIVE));
        });
        create(LIVE,"asset:///teacher.m3u8",factory,true);
        try {
            observeLive();
            await("main continues while teacher loads",()->group.streams.size()==2&&
                    group.master().kind.equals("ppt")&&Boolean.TRUE.equals(observer.state.get("playing")));
            main(()->{
                assertSingleAudio();
                group.streams.get("teacher").onPlayWhenReadyChanged(false,Player.PLAY_WHEN_READY_CHANGE_REASON_AUDIO_FOCUS_LOSS);
                assertTrue("late focus loss from previous owner",group.want);
                return null;
            });
        } finally {
            gate.countDown();
        }
        await("teacher audio restored",()->ready()&&group.master().kind.equals("teacher")&&
                Boolean.TRUE.equals(observer.state.get("playing")));
        main(()->{
            assertSingleAudio();assertEquals("teacher",group.small);
            group.master().onPlayWhenReadyChanged(false,Player.PLAY_WHEN_READY_CHANGE_REASON_AUDIO_FOCUS_LOSS);
            assertFalse("current owner lost audio focus",group.want);
            return null;
        });
    }

    @Test public void livePermissionFailureStopsBothFeeds() throws Exception {
        startLive(LIVE,LIVE);
        await("playing before denial",()->ready()&&rendered.size()==2);
        main(()->{
            group.streams.get("teacher").onPlayerError(transportError("FORBIDDEN"));
            group.play();
            assertEquals("FORBIDDEN",group.snapshot().get("error"));assertFalse(group.want);
            for(ClassroomPlayerGroup.Stream s:group.streams.values()) {
                assertFalse(s.player.getPlayWhenReady());
                assertEquals(Player.STATE_IDLE,s.player.getPlaybackState());
            }
            return null;
        });
    }

    @Test public void liveSyncGuardsWindowAndBacksOffUntilReset() {
        ClassroomPlayerGroup.LiveSync sync=new ClassroomPlayerGroup.LiveSync();
        assertEquals(C.TIME_UNSET,sync.target(0,5000,8000,10000,60000,true));
        assertEquals(7000,sync.delay(0));
        assertEquals(C.TIME_UNSET,sync.target(6999,5000,12000,10000,60000,true));
        assertEquals(17000,sync.target(7000,5000,12000,10000,60000,true));
        // One second of improvement is enough for a second, backward correction.
        assertEquals(4000,sync.target(14000,11000,5000,10000,60000,true));
        assertEquals(C.TIME_UNSET,sync.target(21000,11000,5999,10000,60000,true));
        assertEquals(C.TIME_UNSET,sync.delay(21000));
        assertEquals(C.TIME_UNSET,sync.target(90000,5000,9000,10000,60000,true));
        sync.reset();
        assertEquals(C.TIME_UNSET,sync.target(90000,C.TIME_UNSET,9000,10000,60000,true));
        assertEquals(C.TIME_UNSET,sync.target(97000,5000,C.TIME_UNSET,10000,60000,true));
        assertEquals(C.TIME_UNSET,sync.target(104000,5000,9000,10000,60000,false));
        assertEquals(C.TIME_UNSET,sync.target(111000,5000,9000,10000,C.TIME_UNSET,true));
        assertEquals(C.TIME_UNSET,sync.target(118000,9000,5000,3999,60000,true));
        assertEquals(C.TIME_UNSET,sync.target(125000,5000,9000,52001,60000,true));
        assertEquals(56000,sync.target(132000,5000,9000,52000,60000,true));
        assertEquals(C.TIME_UNSET,sync.target(139000,5000,5500,10000,60000,true));
        assertEquals(0,sync.target(146000,9000,5000,4000,60000,true));
    }

    private AtomicInteger countSeeks(String kind) throws Exception {
        AtomicInteger seeks=new AtomicInteger();
        main(()->{
            group.streams.get(kind).player.addListener(new Player.Listener(){
                @Override public void onPositionDiscontinuity(Player.PositionInfo oldPosition,
                        Player.PositionInfo newPosition,int reason) {
                    if(reason==Player.DISCONTINUITY_REASON_SEEK)seeks.incrementAndGet();
                }
            });
            return null;
        });
        return seeks;
    }
    private void prepareLiveDrift(long drift) throws Exception {
        String timed="asset:///live-sync.m3u8";
        create(timed,timed,()->new AssetDataSource(assets),true);
        await("both live windows ready",this::ready);
        main(()->{
            group.master().player.seekTo(47000);
            group.streams.get("ppt").player.seekTo(47000-drift);
            return null;
        });
        await("known initial live drift",()->{
            long clock=group.master().player.getCurrentLiveOffset();
            long ppt=group.streams.get("ppt").player.getCurrentLiveOffset();
            return ready()&&clock!=C.TIME_UNSET&&ppt!=C.TIME_UNSET&&Math.abs(ppt-clock-drift)<100;
        });
    }
    @Test public void liveSyncCorrectsOnlyFollowerAfterLayoutChange() throws Exception {
        prepareLiveDrift(6000);
        AtomicInteger seeks=countSeeks("ppt"),clockSeeks=countSeeks("teacher");
        observeLive();
        await("first live correction",()->ready()&&seeks.get()==1&&group.master().player.isPlaying());
        main(()->{
            group.pause();
            group.streams.get("ppt").player.seekTo(group.master().player.getCurrentPosition()-6000);
            updates.snapshot();
            return null;
        });
        await("second artificial offset",()->ready()&&seeks.get()==2);
        main(()->{
            group.layout("teacher","ppt");
            group.play();
            updates.snapshot();
            return null;
        });
        await("new layout resets correction history",()->ready()&&seeks.get()==3&&
                Math.abs(group.master().player.getCurrentPosition()-
                        group.streams.get("ppt").player.getCurrentPosition())<1000);
        main(()->{
            assertEquals(0,clockSeeks.get());
            assertSingleAudio();
            return null;
        });
    }

    @Test public void liveWaitIgnoresMovingPositionAndReleasesOnClose() throws Exception {
        prepareLiveDrift(2000);
        AtomicInteger seeks=countSeeks("ppt"),clockSeeks=countSeeks("teacher");
        observeLive();
        await("event-driven start",()->ready()&&rendered.size()==2&&Boolean.TRUE.equals(observer.state.get("playing")));
        long[] initial=main(()->{
            LiveObserver duplicate=new LiveObserver();
            updates.watch(duplicate);
            assertEquals("BUSY",duplicate.error);
            assertSingleAudio();
            return new long[]{observer.deliveries,group.master().player.getCurrentPosition()};
        });
        // Span a dual-feed drift check. Neither time nor duplicate events
        // should generate a new Dart-facing snapshot.
        SystemClock.sleep(7300);
        main(()->{
            assertEquals("A two-second live offset must not cause a seek",0,seeks.get());
            assertEquals(0,clockSeeks.get());
            assertTrue(group.master().player.getCurrentPosition()>initial[1]+5000);
            assertTrue(group.streams.get("ppt").player.getCurrentPosition()>50000);
            assertEquals(initial[0],observer.deliveries);
            group.pause();
            Map<?,?> paused=updates.snapshot();
            assertEquals(false,paused.get("wanted"));
            assertEquals(C.TIME_UNSET,group.liveMaintenanceDelay());
            assertEquals(paused.get("liveRevision"),updates.snapshot().get("liveRevision"));
            return null;
        });
        SystemClock.sleep(450);
        main(()->{
            assertEquals(initial[0],observer.deliveries);
            updates.close(false);
            assertEquals("EXPIRED",observer.error);assertNull(group.onLiveChange);
            return null;
        });
    }

    @Test public void liveStartsNearDefaultPositionAndEndsWhenPlaylistCloses() throws Exception {
        String playlist="asset:///synthetic-live.m3u8";
        AtomicBoolean closed=new AtomicBoolean();
        DataSource.Factory factory=()->new ResolvingDataSource(new AssetDataSource(assets),spec->{
            String path=spec.uri.getPath();
            if(path==null||!path.endsWith(".m3u8"))return spec;
            String name=closed.get()?"live-end.m3u8":"live-start.m3u8";
            return spec.withUri(android.net.Uri.parse("asset:///"+name));
        });
        create(playlist,playlist,factory,true);
        observeLive();
        await("first frames near live edge",()->ready()&&group.master().player.isCurrentMediaItemLive()&&
                group.master().player.getCurrentPosition()>45000&&Boolean.TRUE.equals(observer.state.get("playing")));
        main(()->{
            assertEquals(0,group.duration());assertSingleAudio();
            try{group.seek(0);fail("Unexpected live seek");}catch(IllegalStateException expected){}
            group.liveEdge();
            closed.set(true);
            return null;
        });
        await("live HLS end",()->group.ended()&&!group.want&&Boolean.TRUE.equals(observer.state.get("ended")));
        main(()->{
            assertNull(group.error);assertTrue((Boolean)group.snapshot().get("ended"));
            group.play();assertFalse(group.want);
            return null;
        });
    }

    @Test public void unequalStreamDurationSurvivesLayoutAndReopen() throws Exception {
        create("asset:///short.m3u8","asset:///index.m3u8");
        await("unequal initial streams",this::ready);
        long initial=main(()->{
            long duration=group.duration();
            assertTrue(group.streams.get("teacher").player.getDuration()-duration>10000);
            group.seek(12000);return duration;
        });
        await("unequal paused seek",()->ready()&&Math.abs(group.master().player.getCurrentPosition()-12000)<500);
        main(()->{group.layout("teacher",null);assertEquals(initial,group.duration());assertNear(12000);group.layout("student","teacher");return null;});
        await("longer views only",this::ready);
        main(()->{group.seek(initial-1000);group.play();return null;});
        await("common end without short decoder",()->group.ended()&&!group.want);
        main(()->{assertTrue(group.master().player.getCurrentPosition()<initial+1000);group.play();return null;});
        await("restart at common end",()->ready()&&group.want&&group.master().player.getCurrentPosition()>300&&group.master().player.getCurrentPosition()<3000);
        main(()->{group.pause();return null;});
        main(()->{assertEquals(initial,group.duration());group.layout("ppt","teacher");return null;});
        await("short view restored",this::ready);
        main(()->{assertEquals(initial,group.duration());group.close();return null;});
        create("asset:///short.m3u8","asset:///index.m3u8");
        await("recording reopened",this::ready);
        main(()->{assertEquals(initial,group.duration());return null;});
    }

    @Test public void onlyClockDecodesAudioAndFallbackRestoresIt() throws Exception {
        create("asset:///index.m3u8");
        await("single audio decoder",()->ready()&&group.streams.get("teacher").player.getAudioFormat()!=null&&group.streams.get("ppt").player.getAudioFormat()==null);
        main(()->{assertSingleAudio();group.play();return null;});
        await("audio clock advancing",()->group.master().player.getCurrentPosition()>1000);
        long position=main(()->{group.pause();long p=group.master().player.getCurrentPosition();group.layout("ppt",null);return p;});
        await("PPT audio fallback",()->ready()&&group.streams.get("ppt").player.getAudioFormat()!=null);
        main(()->{assertNear(position);assertSingleAudio();group.layout("ppt","teacher");return null;});
        await("teacher audio restored",()->ready()&&group.streams.get("teacher").player.getAudioFormat()!=null&&group.streams.get("ppt").player.getAudioFormat()==null);
        main(()->{assertNear(position);assertSingleAudio();return null;});
    }

    @Test public void transientFocusStopsBothViewsAndExplicitPausePreventsResume() throws Exception {
        create("asset:///index.m3u8");await("focus ready",this::ready);
        AudioManager audio=(AudioManager)activity.getSystemService(Context.AUDIO_SERVICE);
        AudioFocusRequest request=new AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                .setAudioAttributes(new android.media.AudioAttributes.Builder().setUsage(android.media.AudioAttributes.USAGE_MEDIA).build())
                .setOnAudioFocusChangeListener(change->{},new android.os.Handler(android.os.Looper.getMainLooper())).build();
        try {
            main(()->{group.play();return null;});
            await("focus playing",()->group.master().player.isPlaying()&&group.master().player.getCurrentPosition()>1000);
            main(()->{assertEquals(AudioManager.AUDIOFOCUS_REQUEST_GRANTED,audio.requestAudioFocus(request));return null;});
            await("focus suppressed",()->group.master().player.getPlaybackSuppressionReason()!=Player.PLAYBACK_SUPPRESSION_REASON_NONE);
            long stopped=main(()->{assertFalse((Boolean)group.snapshot().get("playing"));assertTrue(group.want);assertFalse(group.streams.get("ppt").player.getPlayWhenReady());return group.master().player.getCurrentPosition();});
            SystemClock.sleep(700);
            main(()->{assertNear(stopped);audio.abandonAudioFocusRequest(request);return null;});
            await("focus regained",()->group.master().player.isPlaying()&&group.streams.get("ppt").player.isPlaying());
            main(()->{assertEquals(AudioManager.AUDIOFOCUS_REQUEST_GRANTED,audio.requestAudioFocus(request));return null;});
            await("second interruption",()->group.master().player.getPlaybackSuppressionReason()!=Player.PLAYBACK_SUPPRESSION_REASON_NONE);
            main(()->{group.pause();audio.abandonAudioFocusRequest(request);return null;});
            SystemClock.sleep(700);
            main(()->{assertFalse(group.want);assertFalse((Boolean)group.snapshot().get("playing"));for(ClassroomPlayerGroup.Stream stream:group.streams.values())assertFalse(stream.player.getPlayWhenReady());return null;});
        } finally {main(()->{audio.abandonAudioFocusRequest(request);return null;});}
    }
}
