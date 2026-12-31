package app.rememberthis.android

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.viewModels
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import java.util.UUID

class MainActivity : ComponentActivity() {
    private val model by viewModels<RememberThisViewModel>()
    private val pairingPermissions = registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { grants ->
        if (grants[Manifest.permission.CAMERA] == true) model.openScanner() else model.message("Camera permission is needed to scan a pairing code.")
    }
    override fun onCreate(savedInstanceState: Bundle?) { super.onCreate(savedInstanceState); enableEdgeToEdge(); model.initialize(applicationContext)
        setContent { RememberThisTheme { MainScreen(model, {
            val permissions = buildList { add(Manifest.permission.CAMERA); if (android.os.Build.VERSION.SDK_INT >= 33) add(Manifest.permission.NEARBY_WIFI_DEVICES) }
            if (permissions.all { checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }) model.openScanner() else pairingPermissions.launch(permissions.toTypedArray())
        }) } }
    }
    override fun onStart() { super.onStart(); model.startDiscovery() }
    override fun onStop() { model.stopDiscovery(); super.onStop() }
}

class RememberThisViewModel : ViewModel() {
    private lateinit var store: PairingStore
    private lateinit var discovery: LocalDiscovery
    private val _macs = MutableStateFlow<List<PairedMac>>(emptyList()); val macs: StateFlow<List<PairedMac>> = _macs.asStateFlow()
    private val _status = MutableStateFlow("Searching for paired Macs…"); val status = _status.asStateFlow()
    private val _scannerOpen = MutableStateFlow(false); val scannerOpen = _scannerOpen.asStateFlow()
    private val _notice = MutableStateFlow<String?>(null); val notice = _notice.asStateFlow()
    private var pendingInvitation: PairingInvitation? = null
    val reachable get() = discovery.reachable
    fun initialize(context: android.content.Context) { if (::store.isInitialized) return; store = PairingStore(context); _macs.value = store.all(); discovery = LocalDiscovery(context) { store.all() }; viewModelScope.launch { discovery.status.collect { _status.value = it } } }
    fun startDiscovery() { if (::discovery.isInitialized) discovery.start() }
    fun stopDiscovery() { if (::discovery.isInitialized) discovery.stop() }
    fun openScanner() { _scannerOpen.value = true }
    fun scannerClosed() { _scannerOpen.value = false }
    fun codeScanned(value: String) { _scannerOpen.value = false; runCatching { PairingInvitation.fromUri(value) }.onSuccess {
        pendingInvitation = it; discovery.setPairingInvitation(it); discovery.start(); message("Pairing code scanned. Looking for this Mac on the local network…")
    }.onFailure { message(it.message ?: "Invalid pairing code.") } }
    fun remove(mac: PairedMac) { store.remove(mac.id); _macs.value = store.all(); startDiscovery() }
    fun pair(target: ReachableMac) {
        val invitation = pendingInvitation ?: return message("Scan a new pairing code first.")
        viewModelScope.launch {
            runCatching {
                TransferClient().pair(invitation, target, AndroidIdentity(store.context()), android.os.Build.MODEL)
            }.onSuccess { mac ->
                store.save(mac); _macs.value = store.all(); pendingInvitation = null
                discovery.setPairingInvitation(null); discovery.start(); message("Paired with ${mac.name}.")
            }.onFailure { message(it.message ?: "Pairing failed.") }
        }
    }
    fun message(value: String) { _notice.value = value }
    fun dismissMessage() { _notice.value = null }
}

@Composable private fun MainScreen(model: RememberThisViewModel, scan: () -> Unit) {
    val macs by model.macs.collectAsState(); val targets by model.reachable.collectAsState(); val status by model.status.collectAsState(); val scanner by model.scannerOpen.collectAsState(); val notice by model.notice.collectAsState()
    MainContent(macs, targets, status, onScan = scan, onRemove = model::remove, onPair = model::pair)
    if (scanner) QrScanSheet(onResult = model::codeScanned, onDismiss = model::scannerClosed)
    notice?.let { NotebookDialog(it, title = "Remember This", button = "OK", onDismiss = model::dismissMessage) }
}

@Composable internal fun MainContent(
    macs: List<PairedMac>, targets: List<ReachableMac>, status: String,
    onScan: () -> Unit, onRemove: (PairedMac) -> Unit, onPair: (ReachableMac) -> Unit
) {
    val palette = LocalNotebook.current
    Scaffold(
        modifier = Modifier.notebookPage(palette),
        containerColor = Color.Transparent,
        contentColor = palette.ink,
        topBar = { NotebookTopBar("Remember This") },
        floatingActionButton = { SketchButton("Pair Mac", icon = painterResource(R.drawable.doodle_scan), onClick = onScan) }
    ) { padding ->
        LazyColumn(Modifier.padding(padding).fillMaxSize(), contentPadding = PagePadding, verticalArrangement = Arrangement.spacedBy(14.dp)) {
            item {
                Column {
                    Text("Local network", style = MaterialTheme.typography.headlineSmall)
                    Text(status, style = MaterialTheme.typography.bodySmall, color = palette.softInk)
                }
            }
            item { NotebookHeading("Paired Macs") }
            if (macs.isEmpty()) item { NotebookEmptyState("No paired Macs yet. On the Mac, choose Settings → Pair phone, then scan its QR code.") }
            items(macs, key = { it.id }) { mac ->
                val isReachable = targets.any { it.mac.id == mac.id && it.mac.pairingId == mac.pairingId }
                SketchCard(seed = mac.id.hashCode()) {
                    Row(Modifier.padding(start = 16.dp, top = 12.dp, end = 6.dp, bottom = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(mac.name)
                            Text(
                                if (isReachable) "Available on this local network" else "Unavailable until discovered on this network",
                                style = MaterialTheme.typography.bodySmall,
                                color = if (isReachable) palette.pen else palette.softInk
                            )
                        }
                        IconButton(onClick = { onRemove(mac) }) { Icon(painterResource(R.drawable.doodle_trash), "Unpair ${mac.name}", tint = palette.redPen) }
                    }
                }
            }
            if (targets.any { it.mac.pairingId.isEmpty() }) {
                item { NotebookHeading("Mac ready to pair") }
                items(targets.filter { it.mac.pairingId.isEmpty() }, key = { it.mac.id }) { target ->
                    SketchCard(seed = target.mac.id.hashCode()) {
                        Column(Modifier.padding(16.dp)) {
                            Text(target.mac.name)
                            Text("Found on the local network", style = MaterialTheme.typography.bodySmall, color = palette.softInk)
                            Spacer(Modifier.height(10.dp))
                            SketchButton("Pair with this Mac") { onPair(target) }
                        }
                    }
                }
            }
        }
    }
}
