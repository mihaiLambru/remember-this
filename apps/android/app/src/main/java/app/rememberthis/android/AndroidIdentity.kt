package app.rememberthis.android

import android.content.Context
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import java.security.KeyFactory
import java.security.KeyPairGenerator
import java.security.PrivateKey
import java.security.PublicKey
import java.security.Signature
import java.security.spec.PKCS8EncodedKeySpec
import java.security.spec.X509EncodedKeySpec
import java.util.UUID

/**
 * Stable phone identity. Android 10 does not expose an Ed25519 AndroidKeyStore
 * key on every vendor implementation, so the Ed25519 PKCS#8 key is encrypted
 * at rest by an AES-256-GCM MasterKey that is held by Android Keystore.
 */
class AndroidIdentity(context: Context) {
    private val preferences = EncryptedSharedPreferences.create(
        context.applicationContext,
        "remember-this-device-identity-v2",
        MasterKey.Builder(context.applicationContext).setKeyScheme(MasterKey.KeyScheme.AES256_GCM).build(),
        EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
        EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM
    )

    val deviceId: String
    private val privateKey: PrivateKey
    private val publicKey: PublicKey

    init {
        val storedPrivate = preferences.getString("private-key", null)
        val storedPublic = preferences.getString("public-key", null)
        if (storedPrivate != null && storedPublic != null) {
            val factory = KeyFactory.getInstance("Ed25519")
            privateKey = factory.generatePrivate(PKCS8EncodedKeySpec(decodeBase64Url(storedPrivate)))
            publicKey = factory.generatePublic(X509EncodedKeySpec(decodeBase64Url(storedPublic)))
        } else {
            val keyPair = KeyPairGenerator.getInstance("Ed25519").generateKeyPair()
            privateKey = keyPair.private
            publicKey = keyPair.public
            preferences.edit()
                .putString("private-key", encodeBase64Url(privateKey.encoded))
                .putString("public-key", encodeBase64Url(publicKey.encoded))
                .apply()
        }
        deviceId = preferences.getString("device-id", null) ?: UUID.randomUUID().toString().also {
            preferences.edit().putString("device-id", it).apply()
        }
    }

    /** The protocol uses the raw 32-byte RFC 8032 Ed25519 public key. */
    fun rawPublicKey(): ByteArray {
        val encoded = publicKey.encoded
        require(encoded.size >= 32) { "Invalid Ed25519 public key" }
        return encoded.copyOfRange(encoded.size - 32, encoded.size)
    }

    fun sign(message: ByteArray): ByteArray = Signature.getInstance("Ed25519").run {
        initSign(privateKey)
        update(message)
        sign()
    }
}
