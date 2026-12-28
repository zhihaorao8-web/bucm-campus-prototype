package cn.bucm.campus_schedule;

import android.app.Activity;
import android.os.SystemClock;
import androidx.media3.common.*;
import androidx.media3.datasource.DataSource;
import androidx.media3.exoplayer.ExoPlayer;
import androidx.media3.exoplayer.hls.HlsMediaSource;
import androidx.media3.exoplayer.hls.playlist.HlsPlaylistTracker;
import io.flutter.view.TextureRegistry;
import cn.bucm.campusprobe.ClassroomMediaTransport;
import java.util.*;

/** Native decoder/control lifetime, separated from the official WebView flow.
 * The production caller validates every descriptor and supplies the restricted
 * ClassroomDataSource. Only isolated instrumentation supplies an asset factory;
 * no alternate source or diagnostic command is exposed to Flutter.
 */
final class ClassroomPlayerGroup {
    private static final int SMALL_WIDTH=640,SMALL_HEIGHT=360,SMALL_BITRATE=1_200_000;
    private static final long LIVE_CLOCK_GRACE_MS=2000;
    private static final AudioAttributes MEDIA_AUDIO=new AudioAttributes.Builder()
            .setUsage(C.USAGE_MEDIA).setContentType(C.AUDIO_CONTENT_TYPE_MOVIE).build();
    final Activity activity;
    final TextureRegistry textures;
    final DataSource.Factory dataSources;
    final String id=UUID.randomUUID().toString(),watermark;
    final boolean live;
    final LinkedHashMap<String,String> urls=new LinkedHashMap<>();
    final LinkedHashMap<String,Stream> streams=new LinkedHashMap<>();
    String main,small,error;
    boolean want;
    private final Set<String> retried=new HashSet<>(), retired=new HashSet<>();
    private boolean recovering;
    private Stream liveClock;
    private final LiveSync liveSync=new LiveSync();
    Runnable onLiveChange;
    float speed=1;
    // Freeze the initial common timeline once all initial streams are known.
    // Closing a shorter view must not change the recording's resume identity.
    long timelineDuration;

    ClassroomPlayerGroup(Activity activity,TextureRegistry textures,Map<String,String> sources,
            String watermark,DataSource.Factory dataSources) {
        this(activity,textures,sources,watermark,dataSources,false);
    }

    ClassroomPlayerGroup(Activity activity,TextureRegistry textures,Map<String,String> sources,
            String watermark,DataSource.Factory dataSources,boolean live) {
        this.activity=activity;this.textures=textures;this.dataSources=dataSources;this.watermark=watermark;
        this.live=live;
        if(sources.isEmpty()||sources.size()>3||!Arrays.asList("ppt","teacher","student").containsAll(sources.keySet()))
            throw new IllegalArgumentException();
        urls.putAll(sources);
        main=urls.containsKey("ppt")?"ppt":urls.keySet().iterator().next();
        small=urls.containsKey("teacher")&&!main.equals("teacher")?"teacher":null;
        try {layout(main,small);}catch(RuntimeException failure){close();throw failure;}
    }
    void play(){
        // Loading may fail before the initial play command reaches the group.
        if(error!=null||(live&&ended()))return;
        want=true;
        if(ended())seek(0);
    }
    void liveEdge() {
        if(!live||error!=null||ended())throw new IllegalStateException();
        liveSync.reset();
        for(Stream stream:streams.values())stream.player.seekToDefaultPosition();
    }
    void setSpeed(float next) {
        if(live||!Arrays.asList(.75f,1f,1.25f,1.5f,2f).contains(next))throw new IllegalArgumentException();
        speed=next;for(Stream s:streams.values())s.player.setPlaybackSpeed(speed);
    }
    void layout(String nextMain,String nextSmall) {
        if(live&&error==null&&!streams.isEmpty())reconcileLive();
        // A Flutter selection may have been sent just before failover.
        if(live&&(retired.contains(nextMain)||retired.contains(nextSmall)||error!=null||ended()))return;
        if(!urls.containsKey(nextMain)||(nextSmall!=null&&(!urls.containsKey(nextSmall)||nextMain.equals(nextSmall))))
            throw new IllegalArgumentException();
        applyLayout(nextMain,nextSmall);
    }
    private void applyLayout(String nextMain,String nextSmall) {
        long position=master()==null?0:master().player.getCurrentPosition();
        duration();
        main=nextMain;small=nextSmall;
        for(String kind:new ArrayList<>(streams.keySet()))if(!kind.equals(main)&&!kind.equals(small)){streams.remove(kind).close();}
        for(String kind:Arrays.asList(main,small))if(kind!=null&&!streams.containsKey(kind))streams.put(kind,new Stream(kind,position));
        liveClock=null;
        configureStreams();
    }
    private void configureStreams() {
        // Layout changes and audio handoffs both change the reference pair.
        if(live)liveSync.reset();
        Stream clock=master();
        // Relinquish focus before another decoder requests it, regardless of
        // which stream was inserted first.
        for(Stream s:streams.values())if(s!=clock)s.configure(false);
        clock.configure(true);
    }
    private Stream preferredClock(){return streams.containsKey("teacher")?streams.get("teacher"):streams.containsKey("student")?streams.get("student"):streams.get(main);}
    Stream master(){return liveClock!=null?liveClock:preferredClock();}
    void pause(){want=false;activity.getWindow().clearFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);for(Stream s:streams.values())s.player.pause();}
    void seek(long ms){if(live)throw new IllegalStateException();long end=duration();long target=Math.max(0,end>0?Math.min(ms,end):ms);for(Stream s:streams.values())s.player.seekTo(target);}
    long duration(){
        if(live)return 0;
        if(timelineDuration>0)return timelineDuration;
        long result=Long.MAX_VALUE;boolean known=!streams.isEmpty();
        for(Stream s:streams.values()){
            long d=s.player.getDuration();known&=d>0;
            if(d>0)result=Math.min(result,d);
        }
        if(known)timelineDuration=result;
        return result==Long.MAX_VALUE?0:result;
    }
    boolean ended(){
        if(timelineDuration>0&&master()!=null&&master().player.getCurrentPosition()>=timelineDuration)return true;
        for(Stream s:streams.values()) {
            boolean finished=s.player.getPlaybackState()==Player.STATE_ENDED;
            if(live&&!finished)return false;
            if(!live&&finished)return true;
        }
        return live&&!streams.isEmpty();
    }
    private void synchronize(Stream clock) {
        if(!live) {
            long position=clock.player.getCurrentPosition();
            for(Stream stream:streams.values())
                if(stream!=clock&&Math.abs(stream.player.getCurrentPosition()-position)>400)stream.player.seekTo(position);
            return;
        }
        // Only one follower can be open. Compare offsets from each live edge,
        // since the two HLS windows need not start at the same time.
        long now=SystemClock.elapsedRealtime();
        if(small==null||!liveSync.due(now))return;
        Stream follower=streams.get(clock.kind.equals(main)?small:main);
        ExoPlayer player=follower.player;
        if(clock.reconnecting||follower.reconnecting||player.getPlaybackState()!=Player.STATE_READY)return;
        long target=liveSync.target(now,clock.player.getCurrentLiveOffset(),player.getCurrentLiveOffset(),
                player.getCurrentPosition(),player.getDuration(),player.isCurrentMediaItemSeekable());
        if(target!=C.TIME_UNSET)player.seekTo(target);
    }
    static final class LiveSync {
        private static final long INTERVAL_MS=7_000, TOLERANCE_MS=3_000;
        private static final long EDGE_MARGIN_MS=4_000, MIN_IMPROVEMENT_MS=1_000;
        private long nextCheck,driftBeforeSeek;
        private boolean backedOff;

        void reset() {
            nextCheck=driftBeforeSeek=0;
            backedOff=false;
        }
        boolean due(long now){return !backedOff&&now>=nextCheck;}
        long delay(long now) {
            if(backedOff)return C.TIME_UNSET;
            return nextCheck>now?nextCheck-now:INTERVAL_MS;
        }
        long target(long now,long clockOffset,long otherOffset,long position,long length,boolean seekable) {
            if(!due(now))return C.TIME_UNSET;
            nextCheck=now+INTERVAL_MS;
            if(clockOffset==C.TIME_UNSET||otherOffset==C.TIME_UNSET)return C.TIME_UNSET;
            long drift=otherOffset-clockOffset;
            long remaining=Math.abs(drift),previous=driftBeforeSeek;
            driftBeforeSeek=0;
            if(remaining<=TOLERANCE_MS)return C.TIME_UNSET;
            if(previous>0&&previous-remaining<MIN_IMPROVEMENT_MS) {
                // Keyframe or upstream offsets can persist despite a seek.
                backedOff=true;
                return C.TIME_UNSET;
            }
            long target=position+drift;
            if(!seekable||length<=EDGE_MARGIN_MS||target<0||target>length-EDGE_MARGIN_MS)
                return C.TIME_UNSET;
            driftBeforeSeek=remaining;
            return target;
        }
    }
    // Only drift and the clock handoff deadline can change without a Media3 event.
    long liveMaintenanceDelay() {
        if(!want||streams.size()<2||error!=null)return C.TIME_UNSET;
        long now=SystemClock.elapsedRealtime();
        long delay=liveSync.delay(now);
        long since=preferredClock().bufferingSince;
        if(since!=C.TIME_UNSET&&master()==preferredClock()) {
            long remaining=since+LIVE_CLOCK_GRACE_MS-now;
            if(remaining>0&&(delay==C.TIME_UNSET||remaining<delay))delay=remaining;
        }
        return delay;
    }
    private void playbackError(Stream source,PlaybackException failure) {
        if(streams.get(source.kind)!=source||error!=null)return;
        String category="PLAYBACK";
        Throwable cause=failure;
        for(int i=0;i<8&&cause!=null;i++,cause=cause.getCause()) {
            if(cause instanceof ClassroomMediaTransport.Failure)category=((ClassroomMediaTransport.Failure)cause).code;
            if(live&&(cause instanceof HlsPlaylistTracker.PlaylistStuckException||
                    cause instanceof HlsPlaylistTracker.PlaylistResetException))category="PLAYLIST";
        }
        // Only media-local errors may be isolated. Authentication, source
        // validation and unknown transport failures stop the whole session.
        if(!live||!Arrays.asList("PLAYBACK","NETWORK","PLAYLIST","HTTP","TRUNCATED").contains(category)) {
            stopWithError(category);
            return;
        }
        boolean retry="NETWORK".equals(category)||"PLAYLIST".equals(category)||
                failure.errorCode==PlaybackException.ERROR_CODE_BEHIND_LIVE_WINDOW;
        if(retry&&want&&retried.add(source.kind)) {
            liveSync.reset();
            source.reconnecting=true;
            source.firstFrame=false;
            source.player.seekToDefaultPosition();
            source.player.prepare();
        } else source.failure=category;
    }
    private void stopWithError(String category) {
        error=category;
        recovering=false;
        pause();
        // Pausing alone still lets a live playlist refresh in the background.
        if(live)for(Stream stream:streams.values())stream.player.stop();
    }
    // Resolve both callbacks together, outside Media3 listener dispatch. Never
    // open a hidden third feed or restart the healthy decoder on failover.
    private void reconcileLive() {
        Stream survivor=null, dropped=null;
        String failure=null;
        recovering=false;
        for(Stream s:streams.values()) {
            if(s.failure!=null||s.player.getPlaybackState()==Player.STATE_ENDED) {
                if(s.failure!=null)failure=s.failure;
                dropped=s;
            } else {
                survivor=s;
                if(s.firstFrame&&s.player.getPlaybackState()==Player.STATE_READY)s.reconnecting=false;
                recovering|=s.reconnecting;
            }
        }
        if(survivor==null) {
            if(failure!=null)stopWithError(failure);
            return;
        }
        if(dropped!=null) {
            retired.add(dropped.kind);
            urls.remove(dropped.kind);
            applyLayout(survivor.kind,null);
            return;
        }
        if(small==null)return;
        // Keep the other feed moving while the preferred audio clock retries.
        Stream preferred=preferredClock();
        Stream other=streams.get(preferred.kind.equals(main)?small:main);
        boolean stalled=preferred.bufferingSince!=C.TIME_UNSET&&
                SystemClock.elapsedRealtime()-preferred.bufferingSince>=LIVE_CLOCK_GRACE_MS;
        // A short re-prepare can complete before Android delivers focus loss
        // from the previous request. Do not churn ownership on brief stalls.
        boolean useOther=stalled&&!other.reconnecting&&
                (other.player.getPlaybackState()==Player.STATE_READY||master()==other);
        Stream next=useOther?other:preferred;
        if(next!=master()) {
            master().player.pause();
            liveClock=next;
            configureStreams();
        }
    }
    Map<String,Object> snapshot() {
        if(live&&error==null&&!streams.isEmpty())reconcileLive();
        boolean ready=error==null&&!streams.isEmpty();
        Stream clock=master();
        for(Stream s:streams.values()) {
            if(!live||s==clock)ready&=s.player.getPlaybackState()==Player.STATE_READY;
        }
        if(want&&ended())pause();
        boolean advancing=clock!=null&&ready&&want&&clock.player.getPlaybackSuppressionReason()==Player.PLAYBACK_SUPPRESSION_REASON_NONE;
        if(advancing)synchronize(clock);
        for(Stream s:streams.values()){
            boolean next=s==clock?ready&&want:advancing;
            // Reissuing true would request audio focus again during suppression.
            if(s.player.getPlayWhenReady()!=next)s.player.setPlayWhenReady(next);
        }
        boolean playing=advancing&&clock.player.isPlaying()&&(!live||
                (streams.get(main).firstFrame&&streams.get(main).player.isPlaying()));
        if(playing)recovering=false;
        if(playing)activity.getWindow().addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        else activity.getWindow().clearFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        Map<String,Object> result=new HashMap<>();
        result.put("session",id);result.put("main",main);result.put("small",small);result.put("available",new ArrayList<>(urls.keySet()));
        boolean buffering=!ready||(live&&streams.get(main).player.getPlaybackState()==Player.STATE_BUFFERING);
        result.put("playing",playing);result.put("wanted",want);result.put("buffering",buffering&&error==null&&!ended());
        result.put("live",live);result.put("ended",ended());result.put("recovering",recovering);
        result.put("position",live||clock==null?0:clock.player.getCurrentPosition());result.put("duration",duration());result.put("speed",(double)speed);
        result.put("watermark",watermark);result.put("error",error);
        List<Map<String,Object>> values=new ArrayList<>();
        for(Stream s:streams.values()){
            VideoSize size=s.player.getVideoSize();Map<String,Object> item=new HashMap<>();
            item.put("kind",s.kind);item.put("texture",s.surface.id());item.put("width",size.width);item.put("height",size.height);item.put("ratio",size.height>0?(double)size.width*size.pixelWidthHeightRatio/size.height:16./9.);values.add(item);
        }
        result.put("textures",values);return result;
    }
    void close(){pause();liveClock=null;for(Stream s:streams.values())s.close();streams.clear();urls.clear();}

    final class Stream implements Player.Listener {
        final String kind;
        final ExoPlayer player;
        final TextureRegistry.SurfaceProducer surface;
        boolean firstFrame,reconnecting;
        String failure;
        long bufferingSince=C.TIME_UNSET;
        boolean surfaceAvailable=true;
        Stream(String kind,long position) {
            this.kind=kind;
            surface=textures.createSurfaceProducer();
            try {
                surface.setSize(isSmall()?SMALL_WIDTH:1280,isSmall()?SMALL_HEIGHT:720);
                player=new ExoPlayer.Builder(activity).build();
            }
            catch(RuntimeException failure){surface.release();throw failure;}
            try {
                if(isSmall())player.setTrackSelectionParameters(videoParameters().build());
                player.setVideoSurface(surface.getSurface());
                surface.setCallback(new TextureRegistry.SurfaceProducer.Callback(){
                    @Override public void onSurfaceAvailable(){surfaceAvailable=true;player.setVideoSurface(surface.getSurface());}
                    @Override public void onSurfaceCleanup(){
                        surfaceAvailable=false;firstFrame=false;pause();player.clearVideoSurface();
                        if(onLiveChange!=null)onLiveChange.run();
                    }
                });
                player.addListener(this);
                player.setMediaSource(new HlsMediaSource.Factory(dataSources).createMediaSource(MediaItem.fromUri(urls.get(kind))));
                if(!live){player.setPlaybackSpeed(speed);player.seekTo(position);}
                player.prepare();
            }catch(RuntimeException failure){surface.setCallback(null);player.release();surface.release();throw failure;}
        }

        @Override public void onEvents(Player player,Player.Events events) {
            if(onLiveChange!=null&&events.containsAny(Player.EVENT_PLAYBACK_STATE_CHANGED,
                    Player.EVENT_PLAY_WHEN_READY_CHANGED,Player.EVENT_PLAYBACK_SUPPRESSION_REASON_CHANGED,
                    Player.EVENT_IS_PLAYING_CHANGED,Player.EVENT_PLAYER_ERROR,Player.EVENT_VIDEO_SIZE_CHANGED,
                    Player.EVENT_RENDERED_FIRST_FRAME))onLiveChange.run();
        }
        @Override public void onPlaybackStateChanged(int state) {
            if(live)bufferingSince=state==Player.STATE_BUFFERING?SystemClock.elapsedRealtime():C.TIME_UNSET;
            else if(state==Player.STATE_ENDED)pause();
        }
        @Override public void onPlayWhenReadyChanged(boolean playing,int reason) {
            // Focus loss from the previous owner can arrive after handoff.
            if(!playing&&reason==Player.PLAY_WHEN_READY_CHANGE_REASON_AUDIO_FOCUS_LOSS&&this==master())pause();
        }
        @Override public void onVideoSizeChanged(VideoSize size){resizeSurface(size);}
        @Override public void onRenderedFirstFrame(){firstFrame=true;}
        @Override public void onPlayerError(PlaybackException failure){playbackError(this,failure);}

        private boolean isSmall(){return kind.equals(small);}

        private void configure(boolean audible) {
            if(!audible)player.setVolume(0);
            player.setAudioAttributes(MEDIA_AUDIO,audible);
            player.setTrackSelectionParameters(videoParameters()
                    .setTrackTypeDisabled(C.TRACK_TYPE_AUDIO,!audible).build());
            if(audible)player.setVolume(1);
            resizeSurface(player.getVideoSize());
        }

        private TrackSelectionParameters.Builder videoParameters() {
            // Keep Media3's default fallback for a source with no fitting rendition.
            return player.getTrackSelectionParameters().buildUpon()
                    .setMaxVideoSize(isSmall()?SMALL_WIDTH:Integer.MAX_VALUE,
                            isSmall()?SMALL_HEIGHT:Integer.MAX_VALUE)
                    .setMaxVideoBitrate(isSmall()?SMALL_BITRATE:Integer.MAX_VALUE);
        }

        private void resizeSurface(VideoSize video) {
            boolean known=video.width>0&&video.height>0;
            int width=known?video.width:isSmall()?SMALL_WIDTH:1280;
            int height=known?video.height:isSmall()?SMALL_HEIGHT:720;
            if(isSmall()) {
                double scale=Math.min(1.0,Math.min((double)SMALL_WIDTH/width,(double)SMALL_HEIGHT/height));
                width=Math.max(1,(int)Math.round(width*scale));
                height=Math.max(1,(int)Math.round(height*scale));
            }
            if(surface.getWidth()==width&&surface.getHeight()==height)return;
            firstFrame=false;
            surface.setSize(width,height);
            // Flutter's ImageReader producer allocates the new surface on getSurface().
            if(surfaceAvailable)player.setVideoSurface(surface.getSurface());
        }

        void close(){surface.setCallback(null);player.removeListener(this);player.release();surface.release();}
    }
}
