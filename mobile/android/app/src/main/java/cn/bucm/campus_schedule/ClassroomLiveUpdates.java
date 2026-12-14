package cn.bucm.campus_schedule;

import android.os.Handler;
import androidx.media3.common.C;
import io.flutter.plugin.common.MethodChannel;
import java.util.Map;

/** One foreground group, one outstanding wait. All calls run on the main looper. */
final class ClassroomLiveUpdates {
    private final Handler handler;
    private final ClassroomPlayerGroup group;
    private final Runnable check=this::checkForChange;
    private MethodChannel.Result waiting;
    private Map<String,Object> last;
    private long revision;
    private boolean queued;

    ClassroomLiveUpdates(Handler handler,ClassroomPlayerGroup group) {
        if(!group.live)throw new IllegalArgumentException();
        this.handler=handler;
        this.group=group;
        group.onLiveChange=this::schedule;
    }

    // Commands and observations use the same ordered sequence. A command
    // returns its own result immediately, without consuming the pending wait.
    Map<String,Object> snapshot() {
        Map<String,Object> result=read();
        // A command may start or suspend maintenance without a player event.
        schedule();
        return result;
    }

    private Map<String,Object> read() {
        Map<String,Object> next=group.snapshot();
        next.put("liveUpdates",true);
        next.put("liveRevision",revision);
        if(!next.equals(last)) {
            next.put("liveRevision",++revision);
            last=next;
        }
        return last;
    }

    void watch(MethodChannel.Result reply) {
        if(waiting!=null) {
            reply.error("BUSY","直播状态正在等待更新",null);
            return;
        }
        waiting=reply;
        // Also sample changes between preparation and the first wait, or
        // between delivery of an update and registration of its successor.
        schedule();
    }

    private void schedule() {
        if(waiting==null||queued)return;
        queued=true;
        handler.removeCallbacks(check);
        // Never change streams or release decoders inside listener dispatch.
        handler.post(check);
    }

    private void checkForChange() {
        queued=false;
        if(waiting==null)return;
        long before=revision;
        Map<String,Object> state;
        try {
            state=read();
        } catch(RuntimeException failure) {
            fail("PLAYBACK");
            return;
        }
        if(before!=revision||group.error!=null||group.ended()) {
            MethodChannel.Result reply=waiting;
            waiting=null;
            reply.success(state);
        } else if(!queued) {
            long delay=group.liveMaintenanceDelay();
            if(delay!=C.TIME_UNSET)handler.postDelayed(check,delay);
        }
    }

    private void fail(String code) {
        MethodChannel.Result reply=waiting;
        waiting=null;
        if(reply!=null)reply.error(code,"直播状态不可用",null);
    }

    void close(boolean background) {
        group.onLiveChange=null;
        handler.removeCallbacks(check);
        last=null;
        fail(background?"BACKGROUND":"EXPIRED");
    }
}
