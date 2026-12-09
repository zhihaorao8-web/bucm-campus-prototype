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
    private static final long LIVE_DRIFT_MS=3_000;
    private static final long LIVE_SYNC_INTERVAL_MS=7_000;
    private static final long LIVE_EDGE_MARGIN_MS=4_000;
    private static final long LIVE_MIN_IMPROVEMENT_MS=1_000;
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
    private boolean liveRecovered, recovering;
    private long nextLiveSync;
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
        if(live&&(error!=null||ended()))return;
        want=true;
        if(ended())seek(0);
    }
    void liveEdge() {
        if(!live||error!=null||ended())throw new IllegalStateException();
        resetLiveSync();
        for(Stream stream:streams.values())stream.player.seekToDefaultPosition();
    }
    void setSpeed(float next) {
        if(live||!Arrays.asList(.75f,1f,1.25f,1.5f,2f).contains(next))throw new IllegalArgumentException();
        speed=next;for(Stream s:streams.values())s.player.setPlaybackSpeed(speed);
    }
    void layout(String nextMain,String nextSmall) {
        if(!urls.containsKey(nextMain)||(nextSmall!=null&&(!urls.containsKey(nextSmall)||nextMain.equals(nextSmall))))
            throw new IllegalArgumentException();
        long position=master()==null?0:master().player.getCurrentPosition();
        duration();
        main=nextMain;small=nextSmall;
        for(String kind:new ArrayList<>(streams.keySet()))if(!kind.equals(main)&&!kind.equals(small)){streams.remove(kind).close();}
        for(String kind:Arrays.asList(main,small))if(kind!=null&&!streams.containsKey(kind))streams.put(kind,new Stream(kind,position));
        for(Stream s:streams.values()) {
            boolean audible=s==master();
            s.player.setTrackSelectionParameters(s.videoParameters()
                    .setTrackTypeDisabled(C.TRACK_TYPE_AUDIO,!audible).build());
            s.player.setAudioAttributes(MEDIA_AUDIO,audible);
            s.player.setVolume(audible?1:0);
            s.resizeSurface(s.player.getVideoSize());
        }
        if(live)resetLiveSync();
    }
    Stream master(){return streams.containsKey("teacher")?streams.get("teacher"):streams.containsKey("student")?streams.get("student"):streams.get(main);}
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
        for(Stream s:streams.values())if(s.player.getPlaybackState()==Player.STATE_ENDED)return true;
        return false;
    }
    private void synchronize(Stream clock) {
        if(!live) {
            long position=clock.player.getCurrentPosition();
            for(Stream stream:streams.values())
                if(stream!=clock&&Math.abs(stream.player.getCurrentPosition()-position)>400)stream.player.seekTo(position);
            return;
        }
        // Independent HLS feeds can differ by a segment even during steady playback.
        long offset=clock.player.getCurrentLiveOffset(),now=SystemClock.elapsedRealtime();
        if(offset==C.TIME_UNSET||now<nextLiveSync)return;
        nextLiveSync=now+LIVE_SYNC_INTERVAL_MS;
        for(Stream stream:streams.values()) {
            if(stream==clock||stream.liveSyncBackedOff)continue;
            ExoPlayer player=stream.player;
            long other=player.getCurrentLiveOffset();
            if(other==C.TIME_UNSET)continue;
            long drift=other-offset;
            long remainingDrift=Math.abs(drift);
            long previousDrift=stream.liveDriftBeforeSeek;
            stream.liveDriftBeforeSeek=0;
            if(remainingDrift<=LIVE_DRIFT_MS)continue;
            if(previousDrift>0&&previousDrift-remainingDrift<LIVE_MIN_IMPROVEMENT_MS) {
                // A persistent offset can come from the upstream playlists or keyframes.
                stream.liveSyncBackedOff=true;
                continue;
            }
            long position=player.getCurrentPosition();
            long length=player.getDuration();
            long target=position+drift;
            if(!player.isCurrentMediaItemSeekable()||length<=LIVE_EDGE_MARGIN_MS||
                    target<0||target>length-LIVE_EDGE_MARGIN_MS)continue;
            stream.liveDriftBeforeSeek=remainingDrift;
            player.seekTo(target);
        }
    }
    private void resetLiveSync() {
        nextLiveSync=0;
        for(Stream stream:streams.values()) {
            stream.liveDriftBeforeSeek=0;
            stream.liveSyncBackedOff=false;
        }
    }
    private void playbackError(PlaybackException failure) {
        String category="PLAYBACK";
        Throwable cause=failure;
        for(int i=0;i<8&&cause!=null;i++,cause=cause.getCause()) {
            if(cause instanceof ClassroomMediaTransport.Failure)category=((ClassroomMediaTransport.Failure)cause).code;
            if(live&&(cause instanceof HlsPlaylistTracker.PlaylistStuckException||
                    cause instanceof HlsPlaylistTracker.PlaylistResetException))category="PLAYLIST";
        }
        boolean retry="NETWORK".equals(category)||"PLAYLIST".equals(category)||
                failure.errorCode==PlaybackException.ERROR_CODE_BEHIND_LIVE_WINDOW;
        if(live&&retry&&want&&!liveRecovered) {
            liveRecovered=true;
            recovering=true;
            for(Stream stream:streams.values()) {
                stream.firstFrame=false;
                stream.player.seekToDefaultPosition();
                stream.player.prepare();
            }
            return;
        }
        error=category;
        recovering=false;
        pause();
    }
    Map<String,Object> snapshot() {
        boolean ready=error==null&&!streams.isEmpty();
        for(Stream s:streams.values())ready&=s.player.getPlaybackState()==Player.STATE_READY;
        Stream clock=master();
        if(want&&ended())pause();
        boolean advancing=clock!=null&&ready&&want&&clock.player.getPlaybackSuppressionReason()==Player.PLAYBACK_SUPPRESSION_REASON_NONE;
        if(advancing)synchronize(clock);
        for(Stream s:streams.values()){
            boolean next=s==clock?ready&&want:advancing;
            // Reissuing true would request audio focus again during suppression.
            if(s.player.getPlayWhenReady()!=next)s.player.setPlayWhenReady(next);
        }
        boolean playing=advancing&&clock.player.isPlaying()&&(!live||streams.get(main).firstFrame);
        if(playing)recovering=false;
        if(playing)activity.getWindow().addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        else activity.getWindow().clearFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        Map<String,Object> result=new HashMap<>();
        result.put("session",id);result.put("main",main);result.put("small",small);result.put("available",new ArrayList<>(urls.keySet()));
        result.put("playing",playing);result.put("wanted",want);result.put("buffering",!ready&&error==null&&!ended());
        result.put("live",live);result.put("ended",ended());result.put("recovering",recovering);
        result.put("position",clock==null?0:clock.player.getCurrentPosition());result.put("duration",duration());result.put("speed",(double)speed);
        result.put("watermark",watermark);result.put("error",error);
        List<Map<String,Object>> values=new ArrayList<>();
        for(Stream s:streams.values()){
            VideoSize size=s.player.getVideoSize();Map<String,Object> item=new HashMap<>();
            item.put("kind",s.kind);item.put("texture",s.surface.id());item.put("width",size.width);item.put("height",size.height);item.put("ratio",size.height>0?(double)size.width*size.pixelWidthHeightRatio/size.height:16./9.);values.add(item);
        }
        result.put("textures",values);return result;
    }
    void close(){pause();for(Stream s:streams.values())s.close();streams.clear();urls.clear();}

    final class Stream {
        final String kind;
        final ExoPlayer player;
        final TextureRegistry.SurfaceProducer surface;
        private long liveDriftBeforeSeek;
        private boolean liveSyncBackedOff;
        boolean firstFrame;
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
                    @Override public void onSurfaceCleanup(){surfaceAvailable=false;firstFrame=false;pause();player.clearVideoSurface();}
                });
                player.addListener(new Player.Listener(){
                    @Override public void onPlaybackStateChanged(int state){if(state==Player.STATE_ENDED)pause();}
                    @Override public void onPlayWhenReadyChanged(boolean playing,int reason){
                        if(!playing&&reason==Player.PLAY_WHEN_READY_CHANGE_REASON_AUDIO_FOCUS_LOSS)pause();
                    }
                    @Override public void onVideoSizeChanged(VideoSize size){resizeSurface(size);}
                    @Override public void onRenderedFirstFrame(){firstFrame=true;}
                    @Override public void onPlayerError(PlaybackException failure){playbackError(failure);}
                });
                player.setMediaSource(new HlsMediaSource.Factory(dataSources).createMediaSource(MediaItem.fromUri(urls.get(kind))));
                if(!live){player.setPlaybackSpeed(speed);player.seekTo(position);}
                player.prepare();
            }catch(RuntimeException failure){surface.setCallback(null);player.release();surface.release();throw failure;}
        }

        private boolean isSmall(){return kind.equals(small);}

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

        void close(){surface.setCallback(null);player.release();surface.release();}
    }
}
