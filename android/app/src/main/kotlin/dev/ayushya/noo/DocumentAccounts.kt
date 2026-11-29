package dev.ayushya.noo

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.json.JSONObject
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * The accounts [NooDocumentsProvider] may act for. A DocumentsProvider is
 * woken by another app (a file picker, Word, ...) possibly with no Flutter
 * engine running at all, so unlike every Dart-side call it can't be handed
 * credentials per request - they have to already be on disk natively.
 *
 * Dart pushes the active account's `Authorization` header here every time a
 * login is verified (`DocumentsService.register`) and removes it on logout /
 * account removal. The header is an app password (scoped, revocable - see
 * server.md's Login Flow v2), and is stored encrypted with an AES-GCM key
 * that lives in the Android Keystore, rather than plain in
 * `SharedPreferences`, so a backup or a rooted-device prefs dump doesn't
 * hand it over. (Contrast the WorkManager input `Data` the sync jobs use,
 * which does hold the header in plain text - that predates this and is
 * left alone.)
 */
object DocumentAccounts {
    data class Account(
        val id: String,
        val serverUrl: String,
        val username: String,
        val authHeader: String,
    )

    private const val PREFS = "noo_document_accounts"
    private const val KEYSTORE = "AndroidKeyStore"
    private const val KEY_ALIAS = "noo_documents_credentials"
    private const val GCM_TAG_BITS = 128

    @Synchronized
    fun put(context: Context, account: Account) {
        val json = JSONObject()
            .put("serverUrl", account.serverUrl)
            .put("username", account.username)
            .put("auth", encrypt(account.authHeader))
        prefs(context).edit().putString(account.id, json.toString()).apply()
    }

    @Synchronized
    fun remove(context: Context, accountId: String) {
        prefs(context).edit().remove(accountId).apply()
    }

    @Synchronized
    fun get(context: Context, accountId: String): Account? {
        val raw = prefs(context).getString(accountId, null) ?: return null
        return parse(accountId, raw)
    }

    @Synchronized
    fun all(context: Context): List<Account> =
        prefs(context).all.mapNotNull { (id, raw) -> (raw as? String)?.let { parse(id, it) } }
            .sortedBy { it.id }

    private fun parse(id: String, raw: String): Account? = try {
        val json = JSONObject(raw)
        Account(
            id = id,
            serverUrl = json.getString("serverUrl"),
            username = json.getString("username"),
            authHeader = decrypt(json.getString("auth")),
        )
    } catch (e: Exception) {
        // Keystore key lost (e.g. restored onto a new device): treat as
        // signed out until Dart registers the account again on next login.
        null
    }

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun key(): SecretKey {
        val store = KeyStore.getInstance(KEYSTORE).apply { load(null) }
        (store.getKey(KEY_ALIAS, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE)
        generator.init(
            KeyGenParameterSpec.Builder(
                KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build(),
        )
        return generator.generateKey()
    }

    /** `base64(iv) + ":" + base64(ciphertext)`. */
    private fun encrypt(plain: String): String {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key())
        val bytes = cipher.doFinal(plain.toByteArray(Charsets.UTF_8))
        return Base64.encodeToString(cipher.iv, Base64.NO_WRAP) + ":" +
            Base64.encodeToString(bytes, Base64.NO_WRAP)
    }

    private fun decrypt(encoded: String): String {
        val (iv, data) = encoded.split(":", limit = 2)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(
            Cipher.DECRYPT_MODE,
            key(),
            GCMParameterSpec(GCM_TAG_BITS, Base64.decode(iv, Base64.NO_WRAP)),
        )
        return String(cipher.doFinal(Base64.decode(data, Base64.NO_WRAP)), Charsets.UTF_8)
    }
}
