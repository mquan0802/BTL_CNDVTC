package vn.edu.hvnh.group_expense.listener

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * AES-GCM với khoá nằm trong Android Keystore (không bao giờ ra khỏi Keystore). Thay cho
 * EncryptedSharedPreferences — `androidx.security:security-crypto` đã bị Google deprecated toàn bộ,
 * khuyên dùng thẳng Android Keystore (xem Global Constraints của plan). KeyGenParameterSpec có từ API 23.
 */
object SecretBox {
    private const val ALIAS = "bank_listener_key"
    private const val TRANSFORMATION = "AES/GCM/NoPadding"

    private fun key(): SecretKey {
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (keyStore.getKey(ALIAS, null) as SecretKey?)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .build(),
        )
        return generator.generateKey()
    }

    /** Định dạng: [độ dài IV (1 byte)][IV][bản mã + tag], base64. Keystore tự sinh IV nên phải lưu kèm. */
    fun seal(plain: String): String {
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, key())
        val iv = cipher.iv
        val sealed = byteArrayOf(iv.size.toByte()) + iv + cipher.doFinal(plain.toByteArray(Charsets.UTF_8))
        return Base64.encodeToString(sealed, Base64.NO_WRAP)
    }

    fun open(sealed: String): String {
        val data = Base64.decode(sealed, Base64.NO_WRAP)
        val ivLength = data[0].toInt()
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, data, 1, ivLength))
        return String(cipher.doFinal(data, 1 + ivLength, data.size - 1 - ivLength), Charsets.UTF_8)
    }
}
