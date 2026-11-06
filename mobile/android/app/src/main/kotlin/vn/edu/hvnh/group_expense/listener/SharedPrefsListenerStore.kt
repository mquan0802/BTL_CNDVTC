package vn.edu.hvnh.group_expense.listener

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/**
 * `ListenerStore` thật, trên một SharedPreferences riêng. Thứ nhạy cảm (secret, nội dung thông báo
 * trong hàng đợi và trong mẫu hứng) được niêm phong bằng SecretBox; whitelist, mốc thời gian và nhật
 * ký (chỉ mã + kết quả) để trần. `commit()` thay `apply()`: tiến trình có thể bị giết ngay sau đó.
 */
class SharedPrefsListenerStore(context: Context) : ListenerStore {
    private val prefs = context.getSharedPreferences("bank_listener", Context.MODE_PRIVATE)

    override fun config(): ListenerConfig? = readSealed(K_CONFIG)?.let {
        val o = JSONObject(it)
        ListenerConfig(o.getString("baseUrl"), o.getString("deviceId"), o.getString("deviceSecret"))
    }

    fun saveConfig(config: ListenerConfig) {
        writeSealed(
            K_CONFIG,
            JSONObject()
                .put("baseUrl", config.baseUrl)
                .put("deviceId", config.deviceId)
                .put("deviceSecret", config.deviceSecret)
                .toString(),
        )
        prefs.edit().remove(K_REREGISTER).putBoolean(K_SKEW, false).commit()
    }

    fun clearConfig() {
        prefs.edit().remove(K_CONFIG).remove(K_REREGISTER).remove(K_LINKED_USERS).commit()
    }

    override fun whitelist(): Set<String> = prefs.getStringSet(K_WHITELIST, null)?.toSet() ?: emptySet()

    fun channels(): Set<String> = prefs.getStringSet(K_CHANNELS, null)?.toSet() ?: emptySet()

    fun setWhitelist(channels: Set<String>, packages: Set<String>) {
        prefs.edit().putStringSet(K_CHANNELS, channels).putStringSet(K_WHITELIST, packages).commit()
    }

    override fun refCodePrefixes(): Set<String> = prefs.getStringSet(K_REF_CODE_PREFIXES, null)?.toSet() ?: emptySet()

    fun setRefCodePrefixes(prefixes: Set<String>) {
        prefs.edit().putStringSet(K_REF_CODE_PREFIXES, prefixes).commit()
    }

    override fun samplingUntil(): Long = prefs.getLong(K_SAMPLING, 0)

    fun setSamplingUntil(at: Long) {
        prefs.edit().putLong(K_SAMPLING, at).commit()
    }

    override fun queue(): List<PendingEvent> = readSealed(K_QUEUE)?.let { json ->
        JSONArray(json).objects().map { o ->
            PendingEvent(
                o.getString("fingerprint"),
                o.getString("pkg"),
                o.getString("rawText"),
                o.getLong("postedAt"),
                o.getInt("attempts"),
                o.getBoolean("needsAttention"),
                o.optLong("nextAttemptAt", 0),
            )
        }
    } ?: emptyList()

    override fun saveQueue(events: List<PendingEvent>) {
        val array = JSONArray(
            events.map { e ->
                JSONObject()
                    .put("fingerprint", e.fingerprint)
                    .put("pkg", e.pkg)
                    .put("rawText", e.rawText)
                    .put("postedAt", e.postedAt)
                    .put("attempts", e.attempts)
                    .put("needsAttention", e.needsAttention)
                    .put("nextAttemptAt", e.nextAttemptAt)
            },
        )
        writeSealed(K_QUEUE, array.toString())
    }

    fun dropPending(fingerprint: String) = saveQueue(queue().filterNot { it.fingerprint == fingerprint })

    override fun appendLog(entry: LogEntry) {
        val array = JSONArray(
            (log() + entry).takeLast(MAX_LOG).map { e ->
                JSONObject()
                    .put("at", e.at)
                    .put("pkg", e.pkg)
                    .put("refCode", e.refCode ?: JSONObject.NULL)
                    .put("result", e.result)
                    .put("userIds", JSONArray(e.userIds))
            },
        )
        prefs.edit().putString(K_LOG, array.toString()).commit()
    }

    fun log(): List<LogEntry> = prefs.getString(K_LOG, null)?.let { json ->
        JSONArray(json).objects().map { o ->
            LogEntry(
                o.getLong("at"),
                o.getString("pkg"),
                if (o.isNull("refCode")) null else o.getString("refCode"),
                o.getString("result"),
                // Dòng ghi trước Mục 12.2 không có trường này — coi như không thuộc tài khoản nào.
                o.optJSONArray("userIds")?.let { arr -> (0 until arr.length()).map { arr.getString(it) } }.orEmpty(),
            )
        }
    } ?: emptyList()

    override fun appendSample(sample: CapturedSample) {
        val array = JSONArray(
            (samples() + sample).takeLast(MAX_SAMPLES).map { s ->
                JSONObject().put("at", s.at).put("pkg", s.pkg).put("text", s.text)
            },
        )
        writeSealed(K_SAMPLES, array.toString())
    }

    fun samples(): List<CapturedSample> = readSealed(K_SAMPLES)?.let { json ->
        JSONArray(json).objects().map { o -> CapturedSample(o.getLong("at"), o.getString("pkg"), o.getString("text")) }
    } ?: emptyList()

    fun clearSamples() {
        prefs.edit().remove(K_SAMPLES).commit()
    }

    override fun markBankSeen(at: Long) {
        prefs.edit().putLong(K_BANK_SEEN, at).commit()
    }

    fun lastBankSeenAt(): Long? = prefs.getLong(K_BANK_SEEN, 0).takeIf { it > 0 }

    override fun reRegisterReason(): String? = prefs.getString(K_REREGISTER, null)

    override fun setReRegisterReason(reason: String?) {
        prefs.edit().putString(K_REREGISTER, reason).commit()
    }

    override fun clockOffsetMs(): Long = prefs.getLong(K_CLOCK_OFFSET, 0)

    override fun setClockOffsetMs(value: Long) {
        prefs.edit().putLong(K_CLOCK_OFFSET, value).commit()
    }

    /** Tài khoản đã gắn vào thiết bị — Dart ghi, chỉ để màn cài đặt biết tài khoản hiện tại đã gắn chưa (Mục 12.2). */
    fun linkedUserIds(): Set<String> = prefs.getStringSet(K_LINKED_USERS, null)?.toSet() ?: emptySet()

    fun setLinkedUserIds(userIds: Set<String>) {
        prefs.edit().putStringSet(K_LINKED_USERS, userIds).commit()
    }

    fun clockSkew() = prefs.getBoolean(K_SKEW, false)

    override fun setClockSkew(value: Boolean) {
        prefs.edit().putBoolean(K_SKEW, value).commit()
    }

    // Không giải mã được (khoá Keystore mất/hỏng) thì coi như chưa có gì, không làm sập listener.
    private fun readSealed(key: String): String? =
        prefs.getString(key, null)?.let { runCatching { SecretBox.open(it) }.getOrNull() }

    private fun writeSealed(key: String, value: String) {
        prefs.edit().putString(key, SecretBox.seal(value)).commit()
    }

    private fun JSONArray.objects(): List<JSONObject> = (0 until length()).map { getJSONObject(it) }

    private companion object {
        const val K_CONFIG = "config"
        const val K_WHITELIST = "whitelist"
        const val K_CHANNELS = "channels"
        const val K_REF_CODE_PREFIXES = "ref_code_prefixes"
        const val K_SAMPLING = "sampling_until"
        const val K_QUEUE = "queue"
        const val K_LOG = "log"
        const val K_SAMPLES = "samples"
        const val K_BANK_SEEN = "last_bank_seen_at"
        const val K_REREGISTER = "reregister_reason"
        const val K_CLOCK_OFFSET = "clock_offset_ms"
        const val K_LINKED_USERS = "linked_user_ids"
        const val K_SKEW = "clock_skew"
        const val MAX_LOG = 50
        const val MAX_SAMPLES = 20
    }
}
