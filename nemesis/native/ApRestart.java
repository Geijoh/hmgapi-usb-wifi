/*
 * Turns the head unit's projection hotspot off and on again, through the system Wi-Fi service (the call
 * xwtk/wireless.projection's NemAp uses to start it). Run by svc/hotspot.sh as root:
 *   CLASSPATH=<package>/bin/aprestart.jar app_process /system/bin ApRestart
 * Prints one line. Exit 1 if the Wi-Fi service fails.
 */
import java.lang.reflect.Method;

public final class ApRestart {
    static final int AP_DISABLED = 11, AP_FAILED = 14;

    public static void main(String[] a) {
        try {
            Class<?> conf = Class.forName("android.net.wifi.WifiConfiguration");
            Object b = Class.forName("android.os.ServiceManager").getMethod("getService", String.class).invoke(null, "wifi");
            Object wifi = Class.forName("android.net.wifi.IWifiManager$Stub")
                    .getMethod("asInterface", Class.forName("android.os.IBinder")).invoke(null, b);
            if (wifi == null) throw new IllegalStateException("no wifi service");
            Class<?> k = Class.forName("android.net.wifi.IWifiManager");
            Method state = k.getMethod("getWifiApEnabledState");
            Method set = k.getMethod("setWifiApEnabledForConnectivity", conf, boolean.class);
            Object c = k.getMethod("getWifiApConfiguration").invoke(wifi);
            int was = (Integer) state.invoke(wifi), s = was;
            if (was != AP_DISABLED && was != AP_FAILED) {
                set.invoke(wifi, c, false);
                // the framework takes about 7 s to stop the hotspot and unload the driver
                for (int i = 0; i < 40 && (s = (Integer) state.invoke(wifi)) != AP_DISABLED && s != AP_FAILED; i++)
                    Thread.sleep(500);
            }
            set.invoke(wifi, c, true);
            System.out.println("hotspot restarted (state was " + was + ", " + s + " before the start)");
        } catch (Throwable t) {
            Throwable c = t.getCause() != null ? t.getCause() : t; // reflection wraps the service's exception
            System.out.println("ApRestart: " + c);
            System.exit(1);
        }
    }
}
