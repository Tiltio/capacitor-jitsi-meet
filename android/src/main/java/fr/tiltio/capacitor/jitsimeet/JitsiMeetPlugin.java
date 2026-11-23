package fr.tiltio.capacitor.jitsimeet;

import android.app.Activity;
import android.app.Application;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import androidx.annotation.NonNull;
import androidx.localbroadcastmanager.content.LocalBroadcastManager;
import com.getcapacitor.JSObject;
import com.getcapacitor.Logger;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import java.net.MalformedURLException;
import java.net.URL;
import java.util.ArrayList;
import java.util.Iterator;
import java.util.List;
import java.util.Map;
import java.util.TreeSet;
import org.jitsi.meet.sdk.BroadcastEvent;
import org.jitsi.meet.sdk.BroadcastIntentHelper;
import org.jitsi.meet.sdk.JitsiMeet;
import org.jitsi.meet.sdk.JitsiMeetActivity;
import org.jitsi.meet.sdk.JitsiMeetConferenceOptions;
import org.jitsi.meet.sdk.JitsiMeetUserInfo;
import org.json.JSONArray;
import org.json.JSONObject;

/**
 * Jitsi Meet conference in a native full-screen view (Jitsi Meet SDK). The conference runs in the SDK's
 * `JitsiMeetActivity`, over the app; leaving the app during the conference enters Picture-in-Picture (declared by the
 * SDK: `supportsPictureInPicture`). Events sent to JavaScript: `conferenceJoined`, `conferenceTerminated` (`error` when
 * it ended on an error), `readyToClose`.
 */
@CapacitorPlugin(name = "JitsiMeet")
public class JitsiMeetPlugin extends Plugin {

    private static final String TAG = "JitsiMeet";

    /** After this delay, `leave` resolves even without `READY_TO_CLOSE` (conference already closed, hang-up lost). */
    private static final long LEAVE_TIMEOUT_MS = 3000;

    private final Handler handler = new Handler(Looper.getMainLooper());
    private final List<PluginCall> pendingLeaves = new ArrayList<>();
    /** Conference open (between `join` and `READY_TO_CLOSE`): `expand` can bring it back to the front. */
    private volatile boolean inCall = false;

    private final BroadcastReceiver receiver = new BroadcastReceiver() {
        @Override
        public void onReceive(Context context, Intent intent) {
            BroadcastEvent event = new BroadcastEvent(intent);
            if (event.getType() == null) return;
            switch (event.getType()) {
                case CONFERENCE_JOINED:
                    notifyListeners("conferenceJoined", new JSObject());
                    break;
                case CONFERENCE_TERMINATED: {
                    JSObject data = new JSObject();
                    Map<String, Object> payload = event.getData();
                    Object error = payload != null ? payload.get("error") : null;
                    if (error != null) data.put("error", error.toString());
                    notifyListeners("conferenceTerminated", data);
                    break;
                }
                case READY_TO_CLOSE:
                    inCall = false;
                    resolvePendingLeaves();
                    notifyListeners("readyToClose", new JSObject());
                    break;
                default:
                    break;
            }
        }
    };

    /** `JitsiMeetActivity` instances alive (created, not yet destroyed). Main thread only. */
    private int jitsiActivities = 0;

    /**
     * Frees the SDK's React Native runtime once `JitsiMeetActivity` is gone, as the SDK samples do: it would otherwise
     * stay in memory until the app is killed. The post runs after the activity's window detaches, which is when its
     * `JitsiMeetView` gets disposed. Skipped when another conference opened meanwhile: it uses that runtime. The next
     * `join` recreates it.
     */
    private final Application.ActivityLifecycleCallbacks jitsiActivityCallbacks = new Application.ActivityLifecycleCallbacks() {
        @Override
        public void onActivityCreated(@NonNull Activity activity, Bundle savedInstanceState) {
            if (activity instanceof JitsiMeetActivity) jitsiActivities++;
        }

        @Override
        public void onActivityDestroyed(@NonNull Activity activity) {
            if (!(activity instanceof JitsiMeetActivity)) return;
            jitsiActivities--;
            if (activity.isChangingConfigurations()) return;
            handler.post(() -> {
                if (jitsiActivities == 0 && !inCall) JitsiMeet.destroyReactNative();
            });
        }

        @Override
        public void onActivityStarted(@NonNull Activity activity) {}

        @Override
        public void onActivityResumed(@NonNull Activity activity) {}

        @Override
        public void onActivityPaused(@NonNull Activity activity) {}

        @Override
        public void onActivityStopped(@NonNull Activity activity) {}

        @Override
        public void onActivitySaveInstanceState(@NonNull Activity activity, @NonNull Bundle outState) {}
    };

    @Override
    public void load() {
        IntentFilter filter = new IntentFilter();
        filter.addAction(BroadcastEvent.Type.CONFERENCE_JOINED.getAction());
        filter.addAction(BroadcastEvent.Type.CONFERENCE_TERMINATED.getAction());
        filter.addAction(BroadcastEvent.Type.READY_TO_CLOSE.getAction());
        LocalBroadcastManager.getInstance(getContext()).registerReceiver(receiver, filter);
        application().registerActivityLifecycleCallbacks(jitsiActivityCallbacks);
    }

    @Override
    protected void handleOnDestroy() {
        application().unregisterActivityLifecycleCallbacks(jitsiActivityCallbacks);
        LocalBroadcastManager.getInstance(getContext()).unregisterReceiver(receiver);
        handler.removeCallbacksAndMessages(null);
        resolvePendingLeaves();
    }

    @PluginMethod
    public void join(PluginCall call) {
        String serverURL = call.getString("serverURL");
        String room = call.getString("room");
        if (serverURL == null || room == null || room.isEmpty()) {
            call.reject("serverURL and room are required");
            return;
        }
        URL url;
        try {
            url = new URL(serverURL);
        } catch (MalformedURLException e) {
            call.reject("serverURL is not a valid URL", e);
            return;
        }
        JitsiMeetConferenceOptions.Builder builder = new JitsiMeetConferenceOptions.Builder()
            .setServerURL(url)
            .setRoom(room)
            .setAudioMuted(Boolean.TRUE.equals(call.getBoolean("audioMuted", false)))
            .setVideoMuted(Boolean.TRUE.equals(call.getBoolean("videoMuted", false)));
        String token = call.getString("token");
        if (token != null) builder.setToken(token);
        String subject = call.getString("subject");
        if (subject != null) builder.setSubject(subject);
        JitsiMeetUserInfo userInfo = userInfo(call.getObject("userInfo"));
        if (userInfo != null) builder.setUserInfo(userInfo);
        String lang = call.getString("lang");
        if (lang != null) builder.setConfigOverride("defaultLanguage", lang);
        applyFeatureFlags(builder, call.getObject("featureFlags"));
        applyConfigOverrides(builder, call.getObject("configOverrides"));
        builder.setFeatureFlag("pip.enabled", Boolean.TRUE.equals(call.getBoolean("pictureInPicture", true)));

        // Before the launch: a runtime release still pending from the previous conference must not run.
        inCall = true;
        JitsiMeetActivity.launch(getContext(), builder.build());
        call.resolve();
    }

    private Application application() {
        return (Application) getContext().getApplicationContext();
    }

    /**
     * Hangs up, and resolves only once the call screen is closed (`READY_TO_CLOSE`, or after `LEAVE_TIMEOUT_MS`): a
     * conference opened right after must not be closed by this one.
     */
    @PluginMethod
    public void leave(PluginCall call) {
        inCall = false;
        synchronized (pendingLeaves) {
            pendingLeaves.add(call);
        }
        LocalBroadcastManager.getInstance(getContext()).sendBroadcast(BroadcastIntentHelper.buildHangUpIntent());
        handler.postDelayed(this::resolvePendingLeaves, LEAVE_TIMEOUT_MS);
    }

    /**
     * Brings the conference back to the front (left with the back button, or in Picture-in-Picture). The activity is
     * `singleTask`: without conference options, it comes back as is, without joining again.
     */
    @PluginMethod
    public void expand(PluginCall call) {
        if (inCall) {
            Intent intent = new Intent(getContext(), JitsiMeetActivity.class);
            intent.addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT | Intent.FLAG_ACTIVITY_NEW_TASK);
            getContext().startActivity(intent);
        }
        call.resolve();
    }

    private void resolvePendingLeaves() {
        List<PluginCall> calls;
        synchronized (pendingLeaves) {
            calls = new ArrayList<>(pendingLeaves);
            pendingLeaves.clear();
        }
        for (PluginCall pending : calls) pending.resolve();
    }

    private static JitsiMeetUserInfo userInfo(JSObject raw) {
        if (raw == null) return null;
        JitsiMeetUserInfo userInfo = new JitsiMeetUserInfo();
        String displayName = raw.getString("displayName");
        if (displayName != null) userInfo.setDisplayName(displayName);
        String email = raw.getString("email");
        if (email != null) userInfo.setEmail(email);
        String avatarURL = raw.getString("avatarURL");
        if (avatarURL != null) {
            try {
                userInfo.setAvatar(new URL(avatarURL));
            } catch (MalformedURLException e) {
                Logger.warn(TAG, "userInfo.avatarURL ignored: not a valid URL");
            }
        }
        return userInfo;
    }

    /** Booleans, integers (numbers are truncated) and strings. Applied in name order. */
    private static void applyFeatureFlags(JitsiMeetConferenceOptions.Builder builder, JSObject flags) {
        if (flags == null) return;
        for (String name : sortedKeys(flags)) {
            Object value = flags.opt(name);
            if (value instanceof Boolean) {
                builder.setFeatureFlag(name, (Boolean) value);
            } else if (value instanceof Number) {
                builder.setFeatureFlag(name, ((Number) value).intValue());
            } else if (value instanceof String) {
                builder.setFeatureFlag(name, (String) value);
            } else {
                Logger.warn(TAG, "featureFlags." + name + " ignored: unsupported value");
            }
        }
    }

    /** Booleans, integers (numbers are truncated), strings and string arrays. Applied in name order. */
    private static void applyConfigOverrides(JitsiMeetConferenceOptions.Builder builder, JSObject overrides) {
        if (overrides == null) return;
        for (String name : sortedKeys(overrides)) {
            Object value = overrides.opt(name);
            if (value instanceof Boolean) {
                builder.setConfigOverride(name, (Boolean) value);
            } else if (value instanceof Number) {
                builder.setConfigOverride(name, ((Number) value).intValue());
            } else if (value instanceof String) {
                builder.setConfigOverride(name, (String) value);
            } else if (value instanceof JSONArray && isStringArray((JSONArray) value)) {
                JSONArray array = (JSONArray) value;
                String[] strings = new String[array.length()];
                for (int i = 0; i < array.length(); i++) strings[i] = array.optString(i);
                builder.setConfigOverride(name, strings);
            } else {
                Logger.warn(TAG, "configOverrides." + name + " ignored: unsupported value on Android");
            }
        }
    }

    private static boolean isStringArray(JSONArray array) {
        for (int i = 0; i < array.length(); i++) {
            if (!(array.opt(i) instanceof String)) return false;
        }
        return true;
    }

    private static TreeSet<String> sortedKeys(JSONObject object) {
        TreeSet<String> keys = new TreeSet<>();
        Iterator<String> iterator = object.keys();
        while (iterator.hasNext()) keys.add(iterator.next());
        return keys;
    }
}
