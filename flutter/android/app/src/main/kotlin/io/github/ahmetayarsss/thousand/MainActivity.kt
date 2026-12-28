package io.github.ahmetayarsss.thousand

import android.Manifest
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import expo.modules.bildirim.ArkadasWorker
import expo.modules.bildirim.Bildirimler
import expo.modules.bildirim.HatirlatmaWorker
import expo.modules.okuma.OkumaServisi
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import java.util.Locale

/**
 * Dart ile Android kodu arasındaki köprüler (eski Expo modüllerinin, OkumaModule ve BildirimModule'ün karşılığı).
 * Asıl iş expo.modules.okuma.OkumaServisi ve expo.modules.bildirim.* sınıflarında (paket adları eski uygulamadaki
 * gibi kaldı: WorkManager işleri sınıf adıyla kayıtlı, güncellemeden sonra da bulunsunlar).
 *
 *   thousand/okuma: speakGroup, stop, getState, setOptions, setGap, openNotificationSettings
 *   thousand/okuma/olaylar: {tur: wordStart | state | done | ttsError, …}
 *   thousand/bildirim: configure, disable, planla, seen, permission, requestPermission, openSettings, launchTarget,
 *                      cihaz, otomatikBaslatma
 * Bildirime dokunarak açılınca hedef sayfa saklanır (launchTarget); son uygulamalar listesinden açılışta yok sayılır.
 */
class MainActivity : FlutterActivity() {
  private val ana = Handler(Looper.getMainLooper())
  private var olaylar: EventChannel.EventSink? = null
  private val izinBekleyen = mutableListOf<MethodChannel.Result>()

  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    if (savedInstanceState == null) hedefAl(intent)
  }

  // Deneme modu (lib/cekirdek/deneme.dart): adb shell am start -n <paket>/.MainActivity --ez deneme true
  override fun getDartEntrypointArgs(): MutableList<String>? =
    if (intent?.getBooleanExtra("deneme", false) == true) mutableListOf("--deneme") else super.getDartEntrypointArgs()

  override fun onNewIntent(intent: Intent) {
    super.onNewIntent(intent)
    setIntent(intent)
    hedefAl(intent)
  }

  private fun hedefAl(i: Intent?) {
    try {
      if (i == null || (i.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0) return
      val t = i.getStringExtra(Bildirimler.EXTRA_TARGET) ?: return
      i.removeExtra(Bildirimler.EXTRA_TARGET)
      Bildirimler.setTarget(t)
    } catch (e: Exception) {
    }
  }

  private fun gonder(m: Map<String, Any?>) { ana.post { olaylar?.success(m) } }

  private val ilerleme = object : OkumaServisi.Progress {
    override fun onWord(index: Int, word: String?) { gonder(mapOf("tur" to "wordStart", "index" to index, "word" to (word ?: ""))) }
    override fun onState(active: Boolean, paused: Boolean, index: Int, word: String?) {
      gonder(mapOf("tur" to "state", "active" to active, "paused" to paused, "index" to index, "word" to (word ?: "")))
    }
    override fun onDone() { gonder(mapOf("tur" to "done")) }
    override fun onError(msg: String?) { gonder(mapOf("tur" to "ttsError", "msg" to (msg ?: ""))) }
  }

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    val m = flutterEngine.dartExecutor.binaryMessenger
    OkumaServisi.progress = ilerleme

    EventChannel(m, "thousand/okuma/olaylar").setStreamHandler(object : EventChannel.StreamHandler {
      override fun onListen(arguments: Any?, events: EventChannel.EventSink?) { olaylar = events }
      override fun onCancel(arguments: Any?) { olaylar = null }
    })

    MethodChannel(m, "thousand/okuma").setMethodCallHandler { call, r ->
      try {
        when (call.method) {
          "speakGroup" -> {
            val o = call.arguments as? Map<*, *> ?: emptyMap<String, Any?>()
            fun liste(k: String): Array<String> = ((o[k] as? List<*>) ?: emptyList<Any?>()).map { it?.toString() ?: "" }.toTypedArray()
            OkumaServisi.progress = ilerleme
            bildirimIzniIste()
            val i = Intent(this, OkumaServisi::class.java).apply {
              action = OkumaServisi.ACTION_START
              putExtra("words", liste("words"))
              putExtra("slugs", liste("slugs"))
              putExtra("trs", liste("trs"))
              putExtra("says", liste("says"))
              putExtra("levels", liste("levels"))
              putExtra("rate", (o["rate"] as? Number)?.toFloat() ?: 1.0f)
              putExtra("gap", (o["gap"] as? Number)?.toInt() ?: 0)
              putExtra("start", (o["start"] as? Number)?.toInt() ?: 0)
              putExtra("loop", o["loop"] as? Boolean ?: true)
              putExtra("readTr", o["readTr"] as? Boolean ?: false)
            }
            if (Build.VERSION.SDK_INT >= 26) startForegroundService(i) else startService(i)
            r.success(null)
          }
          // Çalışmıyorsa hizmeti boşuna başlatma.
          "stop" -> { OkumaServisi.instance?.requestStop(); r.success(null) }
          "getState" -> {
            val s = OkumaServisi.instance
            r.success(if (s == null || !s.isActiveNow()) mapOf("active" to false)
              else mapOf("active" to true, "paused" to s.isPausedNow(), "index" to s.currentIndex(), "word" to s.currentWord(), "total" to s.total()))
          }
          "setOptions" -> {
            OkumaServisi.instance?.applyOptions(call.argument<Boolean>("loop") ?: true, call.argument<Boolean>("readTr") ?: false)
            r.success(null)
          }
          // Kelimeler arası bekleme (ms): okuma sürerken değişir, yeniden başlatmaz.
          "setGap" -> { OkumaServisi.instance?.applyGap((call.arguments as? Number)?.toInt() ?: 0); r.success(null) }
          "openNotificationSettings" -> { bildirimAyarlari(); r.success(null) }
          else -> r.notImplemented()
        }
      } catch (e: Exception) {
        r.error("okuma", e.message, null)
      }
    }

    MethodChannel(m, "thousand/bildirim").setMethodCallHandler { call, r ->
      try {
        when (call.method) {
          "configure" -> r.success(configure(call.arguments as? Map<*, *> ?: emptyMap<String, Any?>()))
          "disable" -> {
            try { ArkadasWorker.cancel(this) } catch (e: Exception) {}
            synchronized(Bildirimler.LOCK) {
              Bildirimler.prefs(this).edit().remove("url").remove("key").remove("secret").remove("son").remove("bad").apply()
            }
            r.success(null)
          }
          "planla" -> r.success(mapOf("ok" to true, "n" to HatirlatmaWorker.plan(this, JSONArray(call.arguments as? List<*> ?: emptyList<Any?>()))))
          "seen" -> { Bildirimler.saveSon(this, call.arguments as? String); r.success(null) }
          "permission" -> r.success(mapOf("display" to izin()))
          "requestPermission" -> {
            if (Build.VERSION.SDK_INT < 33 || Bildirimler.enabled(this)) {
              r.success(mapOf("display" to izin()))
            } else {
              izinBekleyen.add(r)
              if (izinBekleyen.size == 1) ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.POST_NOTIFICATIONS), IZIN_ISTEGI)
            }
          }
          // Uygulamanın bildirim ayarları (izin kalıcı reddedildiyse tek yol).
          "openSettings" -> { bildirimAyarlari(); r.success(null) }
          "launchTarget" -> {
            val t = Bildirimler.takeTarget()
            r.success(if (t != null) mapOf("sayfa" to t) else emptyMap<String, Any>())
          }
          "cihaz" -> r.success(mapOf("marka" to marka(), "sdk" to Build.VERSION.SDK_INT, "otobas" to OTOBAS_MARKA.any { marka().contains(it) }))
          "otomatikBaslatma" -> r.success(otomatikBaslatma())
          else -> r.notImplemented()
        }
      } catch (e: Exception) {
        r.error("bildirim", e.message, null)
      }
    }
  }

  override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
    super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    if (requestCode != IZIN_ISTEGI) return
    Bildirimler.prefs(this).edit().putBoolean("izin_soruldu", true).apply()
    val d = mapOf("display" to izin())
    val l = izinBekleyen.toList()
    izinBekleyen.clear()
    l.forEach { it.success(d) }
  }

  private fun configure(o: Map<*, *>): Map<String, Any?> {
    val url = o["url"] as? String
    val key = o["key"] as? String
    val secret = o["secret"] as? String
    val son = o["son"] as? String
    if (url.isNullOrBlank() || key.isNullOrBlank() || secret.isNullOrBlank()) throw IllegalArgumentException("url, key ve secret gerekli")
    synchronized(Bildirimler.LOCK) {
      val sp = Bildirimler.prefs(this)
      if (secret == sp.getString("bad", null)) return mapOf("ok" to false, "gecersiz" to true)   // sunucu tanımıyor: Dart yenisini alsın
      val ed = sp.edit().putString("url", url).putString("key", key)
        .putBoolean("t_arkadas", o["arkadas"] != false)
        .putBoolean("t_durt", o["durt"] != false)
      if (secret != sp.getString("secret", null)) {   // yeni anahtar (yeni hesap/telefon): baştan
        ed.putString("secret", secret).remove("son").remove("bad")
        if (Bildirimler.isoMicros(son) != Long.MIN_VALUE) ed.putString("son", son)
      } else if (Bildirimler.later(son, sp.getString("son", null))) {
        ed.putString("son", son)
      }
      ed.apply()
    }
    Bildirimler.ensureFriendsChannel(this)
    ArkadasWorker.schedule(this)
    return mapOf("ok" to true, "izin" to izin())
  }

  /** granted | denied | prompt (prompt: sorulabilir). İzin bir kez sorulup kalıcı reddedildiyse denied. */
  private fun izin(): String {
    if (Bildirimler.enabled(this)) return "granted"
    if (Build.VERSION.SDK_INT < 33) return "denied"   // Android 12 ve altı: ayarlardan kapatılmış
    val soruldu = Bildirimler.prefs(this).getBoolean("izin_soruldu", false)
    val yenidenSorulur = ActivityCompat.shouldShowRequestPermissionRationale(this, Manifest.permission.POST_NOTIFICATIONS)
    return if (!soruldu || yenidenSorulur) "prompt" else "denied"
  }

  // Android 13+: bildirim izni yoksa okuma başlarken iste (okuma bildirimi ve kilit ekranı düğmeleri için).
  private fun bildirimIzniIste() {
    if (Build.VERSION.SDK_INT < 33) return
    if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
      ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.POST_NOTIFICATIONS), 4202)
    }
  }

  private fun ac(i: Intent): Boolean = try { startActivity(i); true } catch (e: Exception) { false }

  // Bazı telefonlarda bildirim ayarı sayfası yok: uygulama ayrıntılarına düş.
  private fun bildirimAyarlari() {
    val i = if (Build.VERSION.SDK_INT >= 26) Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
    else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
    if (!ac(i)) ac(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
  }

  private fun otomatikBaslatma(): Map<String, Any?> {
    for (k in OTOBAS_EKRAN) {
      if (ac(Intent().setComponent(ComponentName(k[0], k[1])))) return mapOf("acildi" to "otobas")
    }
    if (ac(Intent("miui.intent.action.OP_AUTO_START").addCategory(Intent.CATEGORY_DEFAULT))) return mapOf("acildi" to "otobas")
    // uygulama bilgisinde "Otomatik başlatma" anahtarı olabilir
    return mapOf("acildi" to if (ac(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))) "uygulama" else "")
  }

  companion object {
    private const val IZIN_ISTEGI = 4201

    private fun marka() = ((Build.MANUFACTURER ?: "") + " " + (Build.BRAND ?: "")).lowercase(Locale.ROOT).trim()

    /** Otomatik başlatma ayarı olan (arka plan uygulamalarını kendiliğinden kapatan) markalar. */
    private val OTOBAS_MARKA = listOf("xiaomi", "redmi", "poco", "huawei", "honor", "oppo", "realme",
      "oneplus", "vivo", "iqoo", "meizu", "asus", "letv", "leeco")

    /** Markaların otomatik başlatma ekranları (sırayla denenir; ilk açılan kullanılır). */
    private val OTOBAS_EKRAN = listOf(
      arrayOf("com.miui.securitycenter", "com.miui.permcenter.autostart.AutoStartManagementActivity"),
      arrayOf("com.huawei.systemmanager", "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity"),
      arrayOf("com.huawei.systemmanager", "com.huawei.systemmanager.optimize.process.ProtectActivity"),
      arrayOf("com.huawei.systemmanager", "com.huawei.systemmanager.appcontrol.activity.StartupAppControlActivity"),
      arrayOf("com.hihonor.systemmanager", "com.hihonor.systemmanager.startupmgr.ui.StartupNormalAppListActivity"),
      arrayOf("com.coloros.safecenter", "com.coloros.safecenter.permission.startup.StartupAppListActivity"),
      arrayOf("com.coloros.safecenter", "com.coloros.safecenter.startupapp.StartupAppListActivity"),
      arrayOf("com.oppo.safe", "com.oppo.safe.permission.startup.StartupAppListActivity"),
      arrayOf("com.oneplus.security", "com.oneplus.security.chainlaunch.view.ChainLaunchAppListActivity"),
      arrayOf("com.vivo.permissionmanager", "com.vivo.permissionmanager.activity.BgStartUpManagerActivity"),
      arrayOf("com.iqoo.secure", "com.iqoo.secure.ui.phoneoptimize.AddWhiteListActivity"),
      arrayOf("com.iqoo.secure", "com.iqoo.secure.ui.phoneoptimize.BgStartUpManager"),
      arrayOf("com.meizu.safe", "com.meizu.safe.permission.SmartBGActivity"),
      arrayOf("com.asus.mobilemanager", "com.asus.mobilemanager.autostart.AutoStartActivity"),
      arrayOf("com.letv.android.letvsafe", "com.letv.android.letvsafe.AutobootManageActivity"),
    )
  }
}
