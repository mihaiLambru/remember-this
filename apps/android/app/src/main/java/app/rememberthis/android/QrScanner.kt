package app.rememberthis.android

import android.annotation.SuppressLint
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import com.google.mlkit.vision.barcode.BarcodeScannerOptions
import com.google.mlkit.vision.barcode.BarcodeScanning
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.common.InputImage

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun QrScanSheet(onResult: (String) -> Unit, onDismiss: () -> Unit) {
    val lifecycleOwner = LocalLifecycleOwner.current
    ModalBottomSheet(onDismissRequest = onDismiss) {
        Text("Scan the pairing code displayed on your Mac", style = MaterialTheme.typography.headlineSmall, modifier = Modifier.padding(24.dp))
        AndroidView(modifier = Modifier.fillMaxWidth().height(420.dp).padding(horizontal = 16.dp), factory = { context ->
            PreviewView(context).also { view -> bindCamera(view, lifecycleOwner, onResult) }
        })
        TextButton(onClick = onDismiss, modifier = Modifier.padding(16.dp)) { Text("Cancel") }
    }
}

@SuppressLint("UnsafeOptInUsageError")
private fun bindCamera(view: PreviewView, owner: androidx.lifecycle.LifecycleOwner, onResult: (String) -> Unit) {
    val context = view.context
    val future = ProcessCameraProvider.getInstance(context)
    future.addListener({
        val provider = future.get(); provider.unbindAll()
        val preview = Preview.Builder().build().also { it.surfaceProvider = view.surfaceProvider }
        val scanner = BarcodeScanning.getClient(BarcodeScannerOptions.Builder().setBarcodeFormats(Barcode.FORMAT_QR_CODE).build())
        val analysis = ImageAnalysis.Builder().build().also { analyzer ->
            analyzer.setAnalyzer(ContextCompat.getMainExecutor(context)) { imageProxy ->
                val media = imageProxy.image
                if (media == null) imageProxy.close() else scanner.process(InputImage.fromMediaImage(media, imageProxy.imageInfo.rotationDegrees))
                    .addOnSuccessListener { codes -> codes.firstOrNull()?.rawValue?.let(onResult) }
                    .addOnCompleteListener { imageProxy.close() }
            }
        }
        provider.bindToLifecycle(owner, androidx.camera.core.CameraSelector.DEFAULT_BACK_CAMERA, preview, analysis)
    }, ContextCompat.getMainExecutor(context))
}
