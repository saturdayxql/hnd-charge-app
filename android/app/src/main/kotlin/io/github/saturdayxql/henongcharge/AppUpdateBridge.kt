package io.github.saturdayxql.henongcharge

import android.content.ClipData
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.Executors

/** Own-cache APKs only; the OS always asks the user to confirm installation. */
class AppUpdateBridge(private val activity: FlutterActivity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "henongcharge/app_update")
    private val worker = Executors.newSingleThreadExecutor()
    private val packageName = "io.github.saturdayxql.henongcharge"
    private val releaseCertificate = "C578B59276A6B61ADDD41783441EFA97EA5DA23E6670E545489AA9247C2801A7"

    init {
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "getAppInfo" -> {
                        val info = installedPackage()
                        result.success(mapOf(
                            "packageName" to activity.packageName,
                            "versionName" to (info.versionName ?: ""),
                            "versionCode" to versionCode(info),
                            "sdkInt" to Build.VERSION.SDK_INT,
                            "supportedAbis" to Build.SUPPORTED_ABIS.toList(),
                        ))
                    }
                    "getDownloadPath" -> {
                        val directory = File(activity.cacheDir, "updates")
                        check(directory.isDirectory || directory.mkdirs()) { "无法创建更新缓存目录" }
                        result.success(File(directory, "update.apk").absolutePath)
                    }
                    "canInstallPackages" -> result.success(canInstall())
                    "openInstallPermission" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !canInstall()) {
                            activity.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:${activity.packageName}")))
                        } else if (!canInstall()) {
                            activity.startActivity(Intent(Settings.ACTION_SECURITY_SETTINGS))
                        }
                        result.success(null)
                    }
                    "verifyApk", "openInstaller" -> verifyAsync(call, result)
                    "openBrowser" -> {
                        val uri = Uri.parse(call.argument<String>("url") ?: "")
                        check(uri.scheme == "https" && uri.host == "github.com" &&
                            uri.userInfo == null && (uri.port == -1 || uri.port == 443) &&
                            uri.path?.startsWith("/saturdayxql/hnd-charge-app/releases/download/") == true
                        ) { "备用下载地址无效" }
                        activity.startActivity(Intent(Intent.ACTION_VIEW, uri).addCategory(Intent.CATEGORY_BROWSABLE))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (exception: Exception) {
                result.error("UPDATE_PLATFORM", exception.message ?: "无法完成系统操作", null)
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun canInstall(): Boolean = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
        activity.packageManager.canRequestPackageInstalls()
    } else {
        Settings.Secure.getInt(activity.contentResolver, Settings.Secure.INSTALL_NON_MARKET_APPS, 0) == 1
    }

    @Suppress("DEPRECATION")
    private fun installedPackage(): PackageInfo = activity.packageManager.getPackageInfo(
        activity.packageName,
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) PackageManager.GET_SIGNING_CERTIFICATES
        else PackageManager.GET_SIGNATURES,
    )

    @Suppress("DEPRECATION")
    private fun versionCode(info: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) info.longVersionCode
        else info.versionCode.toLong()

    private fun digest(bytes: ByteArray): String =
        MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02X".format(it) }

    @Suppress("DEPRECATION")
    private fun signatures(info: PackageInfo): Set<String> {
        val certificates = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.signingInfo?.apkContentsSigners
        } else info.signatures
        return certificates?.map { digest(it.toByteArray()) }?.toSet() ?: emptySet()
    }

    @Suppress("DEPRECATION")
    private fun verify(call: MethodCall): File {
        val directory = File(activity.cacheDir, "updates").canonicalFile
        val file = File(call.argument<String>("path") ?: "").canonicalFile
        check(file.parentFile == directory && file.name in setOf("update.apk", "update.apk.download.apk")) {
            "更新文件路径无效"
        }
        check(file.isFile) { "更新文件不存在，请重新下载" }
        val expectedBytes = call.argument<Number>("sizeBytes")?.toLong()
        check(expectedBytes != null && expectedBytes > 0 && expectedBytes <= 150000000 && file.length() == expectedBytes) {
            "更新文件大小不符，请重新下载"
        }
        val expectedHash = call.argument<String>("sha256")?.uppercase() ?: ""
        check(Regex("[0-9A-F]{64}").matches(expectedHash)) { "缺少有效的完整性校验信息" }
        val hasher = MessageDigest.getInstance("SHA-256")
        file.inputStream().buffered().use { input ->
            val buffer = ByteArray(65536)
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                hasher.update(buffer, 0, count)
            }
        }
        val actualHash = hasher.digest().joinToString("") { "%02X".format(it) }
        check(MessageDigest.isEqual(actualHash.toByteArray(), expectedHash.toByteArray())) {
            "完整性核验失败，请重新下载"
        }
        val info = activity.packageManager.getPackageArchiveInfo(
            file.absolutePath,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) PackageManager.GET_SIGNING_CERTIFICATES
            else PackageManager.GET_SIGNATURES,
        ) ?: error("无法识别APK，请重新下载")
        check(info.packageName == packageName && activity.packageName == packageName) { "APK包名不匹配，已阻止安装" }
        val installed = installedPackage()
        val expectedCode = call.argument<Number>("versionCode")?.toLong()
        check(expectedCode != null && versionCode(info) == expectedCode && expectedCode > versionCode(installed)) {
            "APK版本不匹配或不是更新版本，已阻止安装"
        }
        check(info.versionName == call.argument<String>("versionName")) { "APK显示版本不匹配，已阻止安装" }
        val apkSignatures = signatures(info)
        check(apkSignatures == setOf(releaseCertificate) && apkSignatures == signatures(installed)) {
            "APK长期签名不匹配，已阻止安装"
        }
        return file
    }

    private fun verifyAsync(call: MethodCall, result: MethodChannel.Result) {
        worker.execute {
            try {
                val file = verify(call)
                activity.runOnUiThread {
                    if (activity.isDestroyed) return@runOnUiThread
                    try {
                        if (call.method == "openInstaller") {
                            check(canInstall()) { "请先允许本应用安装未知来源应用" }
                            val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.updates", file)
                            val intent = Intent(Intent.ACTION_VIEW)
                                .setDataAndType(uri, "application/vnd.android.package-archive")
                                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            intent.clipData = ClipData.newRawUri("APK update", uri)
                            activity.startActivity(intent)
                        }
                        result.success(null)
                    } catch (exception: Exception) {
                        result.error("INSTALL_FAILED", exception.message ?: "无法打开系统安装界面", null)
                    }
                }
            } catch (exception: Exception) {
                activity.runOnUiThread {
                    if (!activity.isDestroyed) result.error("APK_VERIFY_FAILED", exception.message, null)
                }
            }
        }
    }

    fun close() {
        channel.setMethodCallHandler(null)
        worker.shutdown()
    }
}
