package app.rememberthis.android

import android.content.Context
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import org.json.JSONArray
import org.json.JSONObject

class PairingStore(private val context: Context) {
    private val preferences = EncryptedSharedPreferences.create(
        context,
        "remember-this-pairings",
        MasterKey.Builder(context).setKeyScheme(MasterKey.KeyScheme.AES256_GCM).build(),
        EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
        EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM
    )
    init {
        // v2 switches from JSON/DER trust to signed Protobuf plus SPKI pinning.
        // Never silently carry forward records created under the weaker scheme.
        if (preferences.getInt("protocol-major", 0) != 2) {
            preferences.edit().remove("records").putInt("protocol-major", 2).commit()
        }
    }
    fun all(): List<PairedMac> = JSONArray(preferences.getString("records", "[]")).let { records ->
        (0 until records.length()).map { index -> records.getJSONObject(index).toMac() }
    }
    fun save(mac: PairedMac) {
        val updated = all().filterNot { it.id == mac.id } + mac
        preferences.edit().putString("records", JSONArray(updated.map { it.toJson() }).toString()).apply()
    }
    fun remove(id: String) {
        preferences.edit().putString("records", JSONArray(all().filterNot { it.id == id }.map { it.toJson() }).toString()).apply()
    }
    fun context(): Context = context.applicationContext
    private fun PairedMac.toJson() = JSONObject().apply {
        put("id", id); put("pairingId", pairingId); put("name", name)
        put("key", encodeBase64Url(signingPublicKey)); put("pin", encodeBase64Url(tlsSpkiSha256)); put("certificate", encodeBase64Url(certificateDer))
    }
    private fun JSONObject.toMac() = PairedMac(
        getString("id"), getString("pairingId"), getString("name"), decodeBase64Url(getString("key")),
        decodeBase64Url(getString("pin")), decodeBase64Url(getString("certificate"))
    )
}
