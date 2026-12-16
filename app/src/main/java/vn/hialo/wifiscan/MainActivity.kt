package vn.hialo.wifiscan

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.graphics.Color
import android.location.LocationManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.wifi.ScanResult
import android.net.wifi.WifiConfiguration
import android.net.wifi.WifiManager
import android.net.wifi.WifiNetworkSpecifier
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity
import androidx.core.content.ContextCompat

/**
 * Quét WiFi 8x9x — liệt kê mạng WiFi xung quanh, chỉ rõ mạng mở (không mật khẩu)
 * và mạng có khoá. Cho phép kết nối nhanh vào mạng mở. Không bẻ khoá, không dò mật khẩu.
 */
class MainActivity : AppCompatActivity() {

    private lateinit var wifi: WifiManager
    private lateinit var listBox: LinearLayout
    private lateinit var status: TextView
    private var receiver: BroadcastReceiver? = null
    private var scanning = false

    private val bg = Color.parseColor("#0b1020")
    private val card = Color.parseColor("#16213f")
    private val gold = Color.parseColor("#e8c35a")
    private val green = Color.parseColor("#4fd07a")
    private val ink = Color.parseColor("#e9e9ee")
    private val mute = Color.parseColor("#9aa2bd")

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
        setContentView(buildUi())
        askPermissions()
    }

    // ---------------------------------------------------------------- giao diện

    private fun dp(v: Int): Int = (v * resources.displayMetrics.density).toInt()

    private fun buildUi(): View {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(bg)
        }

        val header = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(18), dp(22), dp(18), dp(14))
        }
        header.addView(TextView(this).apply {
            text = "Quét WiFi 8x9x"
            setTextColor(gold)
            textSize = 24f
            setTypeface(typeface, android.graphics.Typeface.BOLD)
        })
        header.addView(TextView(this).apply {
            text = "Tìm mạng WiFi quanh bạn. Mạng mở thì bấm để kết nối."
            setTextColor(mute)
            textSize = 13f
            setPadding(0, dp(4), 0, 0)
        })
        root.addView(header)

        val scanBtn = Button(this).apply {
            text = "QUÉT MẠNG WIFI"
            setTextColor(Color.parseColor("#20180a"))
            setBackgroundColor(gold)
            textSize = 16f
            setOnClickListener { startScan() }
        }
        root.addView(scanBtn, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, dp(52)
        ).apply { setMargins(dp(18), 0, dp(18), dp(8)) })

        status = TextView(this).apply {
            text = "Nhấn nút để bắt đầu quét."
            setTextColor(mute)
            textSize = 13f
            setPadding(dp(18), 0, dp(18), dp(8))
        }
        root.addView(status)

        val scroll = ScrollView(this)
        listBox = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(12), 0, dp(12), dp(24))
        }
        scroll.addView(listBox)
        root.addView(scroll, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, 0, 1f
        ))
        return root
    }

    // ---------------------------------------------------------------- quyền

    private fun neededPerms(): Array<String> {
        val p = mutableListOf(Manifest.permission.ACCESS_FINE_LOCATION)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            p.add(Manifest.permission.NEARBY_WIFI_DEVICES)
        }
        return p.toTypedArray()
    }

    private fun hasPerms(): Boolean = neededPerms().all {
        ContextCompat.checkSelfPermission(this, it) == PackageManager.PERMISSION_GRANTED
    }

    private fun askPermissions() {
        if (!hasPerms()) requestPermissions(neededPerms(), 1)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) {
            startScan()
        } else {
            status.text = "Cần cấp quyền vị trí thì mới quét được WiFi (yêu cầu của Android)."
        }
    }

    // ---------------------------------------------------------------- quét

    private fun locationOn(): Boolean {
        val lm = getSystemService(Context.LOCATION_SERVICE) as LocationManager
        return lm.isProviderEnabled(LocationManager.GPS_PROVIDER) ||
            lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER)
    }

    private fun startScan() {
        if (!hasPerms()) { askPermissions(); return }
        if (!wifi.isWifiEnabled) {
            status.text = "WiFi đang tắt — hãy bật WiFi rồi quét lại."
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startActivity(Intent(Settings.Panel.ACTION_WIFI))
            }
            return
        }
        if (!locationOn()) {
            status.text = "Hãy bật Vị trí (Location) của máy — Android bắt buộc để quét WiFi."
            startActivity(Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS))
            return
        }
        if (scanning) return
        scanning = true
        status.text = "Đang quét..."
        registerReceiver()
        val ok = wifi.startScan()
        // Nhiều máy chặn quét liên tục; vẫn đọc kết quả gần nhất sau giây lát.
        Handler(Looper.getMainLooper()).postDelayed({
            if (scanning) { render(wifi.scanResults); finishScan() }
        }, 4000)
        if (!ok) {
            Handler(Looper.getMainLooper()).postDelayed({
                if (scanning) { render(wifi.scanResults); finishScan() }
            }, 300)
        }
    }

    private fun finishScan() {
        scanning = false
        receiver?.let { runCatching { unregisterReceiver(it) } }
        receiver = null
    }

    private fun registerReceiver() {
        receiver?.let { runCatching { unregisterReceiver(it) } }
        receiver = object : BroadcastReceiver() {
            override fun onReceive(c: Context?, i: Intent?) {
                render(wifi.scanResults)
                finishScan()
            }
        }
        registerReceiver(receiver, IntentFilter(WifiManager.SCAN_RESULTS_AVAILABLE_ACTION))
    }

    // ---------------------------------------------------------------- hiển thị

    private fun isOpen(r: ScanResult): Boolean {
        val cap = r.capabilities.uppercase()
        return !(cap.contains("WPA") || cap.contains("WEP") ||
            cap.contains("PSK") || cap.contains("EAP") || cap.contains("SAE"))
    }

    private fun security(r: ScanResult): String {
        val cap = r.capabilities.uppercase()
        return when {
            cap.contains("SAE") || cap.contains("WPA3") -> "WPA3"
            cap.contains("WPA2") || cap.contains("RSN") -> "WPA2"
            cap.contains("WPA") -> "WPA"
            cap.contains("WEP") -> "WEP"
            else -> "Mở"
        }
    }

    @Suppress("DEPRECATION")
    private fun ssidOf(r: ScanResult): String {
        val s = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            r.wifiSsid?.toString()?.trim('"') ?: ""
        } else r.SSID
        return if (s.isNullOrBlank()) "(mạng ẩn)" else s
    }

    private fun render(results: List<ScanResult>) {
        listBox.removeAllViews()
        val seen = HashSet<String>()
        val sorted = results
            .filter { seen.add(ssidOf(it) + "|" + security(it)) }
            .sortedByDescending { it.level }
        if (sorted.isEmpty()) {
            status.text = "Không thấy mạng nào. Thử lại gần chỗ có WiFi."
            return
        }
        val opens = sorted.count { isOpen(it) }
        status.text = "Thấy ${sorted.size} mạng — ${opens} mạng mở (không mật khẩu)."
        for (r in sorted) listBox.addView(row(r))
    }

    private fun bars(level: Int): String {
        val n = WifiManager.calculateSignalLevel(level, 5) // 0..4
        return "▮".repeat(n + 1) + "▯".repeat(4 - n)
    }

    private fun row(r: ScanResult): View {
        val open = isOpen(r)
        val box = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(card)
            setPadding(dp(14), dp(12), dp(14), dp(12))
        }
        val lp = LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply { setMargins(dp(6), dp(5), dp(6), dp(5)) }

        val top = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
        top.addView(TextView(this).apply {
            text = ssidOf(r)
            setTextColor(ink)
            textSize = 17f
            setTypeface(typeface, android.graphics.Typeface.BOLD)
        }, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f))
        top.addView(TextView(this).apply {
            text = bars(r.level)
            setTextColor(if (r.level > -67) green else gold)
            textSize = 15f
        })
        box.addView(top)

        box.addView(TextView(this).apply {
            val tag = if (open) "● MỞ — không cần mật khẩu" else "🔒 Có khoá (${security(r)})"
            text = "$tag   ·   ${r.level} dBm"
            setTextColor(if (open) green else mute)
            textSize = 13f
            setPadding(0, dp(4), 0, 0)
        })

        if (open) {
            box.addView(Button(this).apply {
                text = "Kết nối mạng này"
                setTextColor(Color.parseColor("#06210f"))
                setBackgroundColor(green)
                textSize = 14f
                setOnClickListener { connectOpen(ssidOf(r)) }
            }, LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, dp(44)
            ).apply { setMargins(0, dp(10), 0, 0) })
        } else {
            box.addView(TextView(this).apply {
                text = "Mạng này có mật khẩu. Nếu là WiFi của bạn, mở Cài đặt WiFi để nhập mật khẩu."
                setTextColor(mute)
                textSize = 12f
                setPadding(0, dp(6), 0, 0)
            })
        }
        box.setOnClickListener {
            if (!open && Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startActivity(Intent(Settings.Panel.ACTION_WIFI))
            }
        }
        val holder = LinearLayout(this)
        holder.addView(box, lp)
        return holder
    }

    // ---------------------------------------------------------------- kết nối mạng mở

    private fun connectOpen(ssid: String) {
        if (ssid.startsWith("(")) {
            Toast.makeText(this, "Mạng ẩn không kết nối tự động được.", Toast.LENGTH_SHORT).show()
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val specifier = WifiNetworkSpecifier.Builder().setSsid(ssid).build()
            val request = NetworkRequest.Builder()
                .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
                .setNetworkSpecifier(specifier)
                .build()
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            Toast.makeText(this, "Đang kết nối tới \"$ssid\"...", Toast.LENGTH_SHORT).show()
            cm.requestNetwork(request, object : ConnectivityManager.NetworkCallback() {
                override fun onAvailable(network: Network) {
                    cm.bindProcessToNetwork(network)
                    runOnUiThread {
                        Toast.makeText(this@MainActivity,
                            "Đã kết nối \"$ssid\".", Toast.LENGTH_LONG).show()
                    }
                }
                override fun onUnavailable() {
                    runOnUiThread {
                        Toast.makeText(this@MainActivity,
                            "Không kết nối được \"$ssid\".", Toast.LENGTH_LONG).show()
                    }
                }
            })
        } else {
            connectLegacy(ssid)
        }
    }

    @Suppress("DEPRECATION")
    private fun connectLegacy(ssid: String) {
        val conf = WifiConfiguration().apply {
            SSID = "\"" + ssid + "\""
            allowedKeyManagement.set(WifiConfiguration.KeyMgmt.NONE)
        }
        val id = wifi.addNetwork(conf)
        if (id == -1) {
            Toast.makeText(this, "Không thêm được mạng.", Toast.LENGTH_SHORT).show()
            return
        }
        wifi.disconnect()
        wifi.enableNetwork(id, true)
        wifi.reconnect()
        Toast.makeText(this, "Đang kết nối tới \"$ssid\"...", Toast.LENGTH_SHORT).show()
    }

    override fun onDestroy() {
        super.onDestroy()
        finishScan()
    }
}
