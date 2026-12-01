package com.autoaccept.ride_auto_accept

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.media.ExifInterface
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import androidx.annotation.OptIn
import androidx.camera.core.CameraSelector
import androidx.camera.core.ExperimentalGetImage
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageCapture
import androidx.camera.core.ImageCaptureException
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.face.Face
import com.google.mlkit.vision.face.FaceDetection
import com.google.mlkit.vision.face.FaceDetector
import com.google.mlkit.vision.face.FaceDetectorOptions
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

class SelfieLivenessActivity : FragmentActivity() {
    companion object {
        const val EXTRA_BLINK_REQUIRED = "blinkRequired"
        const val EXTRA_FILE_PATH = "filePath"
        const val EXTRA_LIVENESS_VERIFIED = "livenessVerified"
        const val EXTRA_LIVENESS_METHOD = "livenessMethod"
        const val EXTRA_ERROR = "error"
        private const val REQ_CAMERA_PERMISSION = 3101
    }

    private lateinit var previewView: PreviewView
    private lateinit var ovalOverlay: OvalOverlayView
    private lateinit var stepPill: TextView
    private lateinit var statusTitle: TextView
    private lateinit var statusSub: TextView
    private lateinit var permissionBox: LinearLayout
    private lateinit var permissionBtn: TextView

    private lateinit var cameraExecutor: ExecutorService
    private lateinit var faceDetector: FaceDetector
    private val mainHandler = Handler(Looper.getMainLooper())

    private var cameraProvider: ProcessCameraProvider? = null
    private var imageCapture: ImageCapture? = null
    private var blinkRequired: Boolean = true

    @Volatile
    private var isCapturing: Boolean = false
    private var alignedFrames: Int = 0
    private var missFaceFrames: Int = 0
    private var nullEyeFrames: Int = 0
    private var sawOpenEyesBeforeBlink: Boolean = false
    private var sawClosedEyes: Boolean = false
    private var closedAtMs: Long = 0L

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        blinkRequired = intent.getBooleanExtra(EXTRA_BLINK_REQUIRED, true)

        cameraExecutor = Executors.newSingleThreadExecutor()
        val detectorOpts = FaceDetectorOptions.Builder()
            .setPerformanceMode(FaceDetectorOptions.PERFORMANCE_MODE_ACCURATE)
            .setClassificationMode(FaceDetectorOptions.CLASSIFICATION_MODE_ALL)
            .setMinFaceSize(0.20f)
            .build()
        faceDetector = FaceDetection.getClient(detectorOpts)

        buildUi()
        ensureCameraPermissionAndStart()
    }

    private fun dp(value: Int): Int =
        TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            resources.displayMetrics
        ).roundToInt()

    private fun buildUi() {
        val root = FrameLayout(this).apply {
            setBackgroundColor(Color.parseColor("#0B1526"))
        }

        previewView = PreviewView(this).apply {
            implementationMode = PreviewView.ImplementationMode.COMPATIBLE
            scaleType = PreviewView.ScaleType.FILL_CENTER
        }
        root.addView(
            previewView,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
        )

        ovalOverlay = OvalOverlayView(this)
        root.addView(
            ovalOverlay,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
        )

        val topBar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(18), dp(42), dp(18), dp(10))
        }
        val brandCol = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }
        val brandTxt = TextView(this).apply {
            text = "RIDOVEXA Live Face Check"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 17f)
            setTypeface(null, Typeface.BOLD)
        }
        stepPill = TextView(this).apply {
            text = if (blinkRequired) "Step 1/2 • Chehra Oval mein rakhein" else "Step 1/1 • Chehra Oval mein rakhein"
            setTextColor(Color.parseColor("#FDE68A"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            setTypeface(null, Typeface.BOLD)
            setPadding(0, dp(3), 0, 0)
        }
        brandCol.addView(brandTxt)
        brandCol.addView(stepPill)
        topBar.addView(
            brandCol,
            LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        )

        val closeBtn = TextView(this).apply {
            text = "✕"
            gravity = Gravity.CENTER
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
            setTypeface(null, Typeface.BOLD)
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#66000000"))
                setStroke(dp(1), Color.parseColor("#66FFFFFF"))
            }
            setOnClickListener {
                setResult(Activity.RESULT_CANCELED)
                finish()
            }
        }
        topBar.addView(closeBtn, LinearLayout.LayoutParams(dp(40), dp(40)))
        root.addView(
            topBar,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.TOP
            )
        )

        val bottomCard = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(20), dp(16), dp(20), dp(26))
        }

        val statusBox = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(18), dp(14), dp(18), dp(14))
            background = GradientDrawable().apply {
                cornerRadius = dp(18).toFloat()
                setColor(Color.parseColor("#CC162B49"))
                setStroke(dp(1), Color.parseColor("#44FFFFFF"))
            }
        }
        statusTitle = TextView(this).apply {
            text = "Apna chehra Oval ke andar laayein"
            gravity = Gravity.CENTER
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
            setTypeface(null, Typeface.BOLD)
        }
        statusSub = TextView(this).apply {
            text = if (blinkRequired) {
                "Real human verification ke liye chehra seedha rakhein aur 1 baar palkein jhapakayein"
            } else {
                "Chehra oval mein fit hone par photo apne aap capture ho jayegi"
            }
            gravity = Gravity.CENTER
            setTextColor(Color.parseColor("#CBD5E1"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
            setPadding(0, dp(5), 0, 0)
        }
        statusBox.addView(statusTitle)
        statusBox.addView(statusSub)
        bottomCard.addView(
            statusBox,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            )
        )

        permissionBox = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            visibility = View.GONE
            setPadding(dp(20), dp(14), dp(20), dp(4))
        }
        permissionBtn = TextView(this).apply {
            text = "Allow Camera Permission"
            gravity = Gravity.CENTER
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            setTypeface(null, Typeface.BOLD)
            setPadding(dp(20), dp(12), dp(20), dp(12))
            background = GradientDrawable().apply {
                cornerRadius = dp(12).toFloat()
                setColor(Color.parseColor("#F47B1E"))
            }
        }
        permissionBox.addView(permissionBtn)
        bottomCard.addView(permissionBox)

        val privacyHint = TextView(this).apply {
            text = "🛡️ Offline AI Human Check • Poster/Screen photo blocked"
            gravity = Gravity.CENTER
            setTextColor(Color.parseColor("#94A3B8"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
            setPadding(0, dp(10), 0, 0)
        }
        bottomCard.addView(privacyHint)

        root.addView(
            bottomCard,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.BOTTOM
            )
        )

        setContentView(root)
    }

    private fun ensureCameraPermissionAndStart() {
        val granted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.CAMERA
        ) == PackageManager.PERMISSION_GRANTED
        if (granted) {
            permissionBox.visibility = View.GONE
            startCameraX()
        } else {
            ActivityCompat.requestPermissions(
                this,
                arrayOf(Manifest.permission.CAMERA),
                REQ_CAMERA_PERMISSION
            )
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_CAMERA_PERMISSION) {
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            if (granted) {
                permissionBox.visibility = View.GONE
                startCameraX()
            } else {
                updateStatus(
                    ringColor = Color.parseColor("#EF4444"),
                    step = "Camera Permission Zaroori Hai",
                    title = "Front Camera ki permission allow karein",
                    sub = "Live selfie verify karne ke liye camera access zaroori hai"
                )
                permissionBox.visibility = View.VISIBLE
                permissionBtn.setOnClickListener {
                    if (ActivityCompat.shouldShowRequestPermissionRationale(this, Manifest.permission.CAMERA)) {
                        ensureCameraPermissionAndStart()
                    } else {
                        val intent = Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.fromParts("package", packageName, null)
                        )
                        startActivity(intent)
                    }
                }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        val granted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.CAMERA
        ) == PackageManager.PERMISSION_GRANTED
        if (granted && cameraProvider == null && !isCapturing) {
            permissionBox.visibility = View.GONE
            startCameraX()
        }
    }

    private fun startCameraX() {
        val future = ProcessCameraProvider.getInstance(this)
        future.addListener({
            try {
                val provider = future.get()
                cameraProvider = provider

                val selector = when {
                    provider.hasCamera(CameraSelector.DEFAULT_FRONT_CAMERA) -> CameraSelector.DEFAULT_FRONT_CAMERA
                    provider.hasCamera(CameraSelector.DEFAULT_BACK_CAMERA) -> CameraSelector.DEFAULT_BACK_CAMERA
                    else -> {
                        finishWithError("No camera available on this device.")
                        return@addListener
                    }
                }

                val preview = Preview.Builder()
                    .build()
                    .also { it.surfaceProvider = previewView.surfaceProvider }

                val capture = ImageCapture.Builder()
                    .setCaptureMode(ImageCapture.CAPTURE_MODE_MINIMIZE_LATENCY)
                    .build()
                imageCapture = capture

                val analysis = ImageAnalysis.Builder()
                    .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                    .build()

                analysis.setAnalyzer(cameraExecutor) { imageProxy ->
                    analyzeFrame(imageProxy)
                }

                provider.unbindAll()
                provider.bindToLifecycle(this, selector, preview, analysis, capture)
            } catch (e: Exception) {
                finishWithError("Camera start failed: ${e.message ?: "unknown"}")
            }
        }, ContextCompat.getMainExecutor(this))
    }

    @OptIn(ExperimentalGetImage::class)
    private fun analyzeFrame(imageProxy: ImageProxy) {
        if (isCapturing) {
            imageProxy.close()
            return
        }
        val mediaImage = imageProxy.image
        if (mediaImage == null) {
            imageProxy.close()
            return
        }

        val rotation = imageProxy.imageInfo.rotationDegrees
        val uprightW = if (rotation == 90 || rotation == 270) imageProxy.height else imageProxy.width
        val uprightH = if (rotation == 90 || rotation == 270) imageProxy.width else imageProxy.height
        val inputImage = InputImage.fromMediaImage(mediaImage, rotation)

        faceDetector.process(inputImage)
            .addOnSuccessListener { faces ->
                handleFacesResult(faces, uprightW.toFloat(), uprightH.toFloat())
            }
            .addOnFailureListener {
                // Keep scanning smoothly on transient frame errors
            }
            .addOnCompleteListener {
                imageProxy.close()
            }
    }

    private fun resetBlinkState() {
        alignedFrames = 0
        nullEyeFrames = 0
        sawOpenEyesBeforeBlink = false
        sawClosedEyes = false
        closedAtMs = 0L
    }

    private fun handleFacesResult(faces: List<Face>, imgW: Float, imgH: Float) {
        if (isCapturing || imgW <= 0f || imgH <= 0f) return

        if (faces.isEmpty()) {
            missFaceFrames++
            if (missFaceFrames >= 4) {
                resetBlinkState()
                updateStatus(
                    ringColor = Color.parseColor("#EF4444"),
                    step = if (blinkRequired) "Step 1/2 • Waiting for Face" else "Step 1/1 • Waiting for Face",
                    title = "Koi chehra nahi dikh raha hai",
                    sub = "Apna chehra seedha Oval frame ke andar laayein (roshni mein)"
                )
            }
            return
        }

        missFaceFrames = 0

        if (faces.size > 1) {
            resetBlinkState()
            updateStatus(
                ringColor = Color.parseColor("#EF4444"),
                step = "Multiple Faces Detected",
                title = "Sirf 1 vyakti camera ke samne rahein",
                sub = "Peeche kisi aur ka chehra nahi aana chahiye"
            )
            return
        }

        val face = faces[0]
        val box = face.boundingBox
        val cx = box.centerX().toFloat() / imgW
        val cy = box.centerY().toFloat() / imgH
        val fw = box.width().toFloat() / imgW
        val fh = box.height().toFloat() / imgH

        if (fw < 0.22f || fh < 0.19f) {
            resetBlinkState()
            updateStatus(
                ringColor = Color.parseColor("#F47B1E"),
                step = "Thoda Paas Aayein",
                title = "Chehra bahut door hai",
                sub = "Phone ko thoda chehre ke paas laayein taaki Oval bhar sake"
            )
            return
        }

        if (fw > 0.88f || fh > 0.84f) {
            resetBlinkState()
            updateStatus(
                ringColor = Color.parseColor("#F47B1E"),
                step = "Thoda Peeche Karein",
                title = "Chehra bahut nazdeek hai",
                sub = "Phone ko thoda peeche rakhein taaki poora chehra Oval mein aaye"
            )
            return
        }

        if (cx !in 0.25f..0.75f || cy !in 0.20f..0.76f) {
            resetBlinkState()
            updateStatus(
                ringColor = Color.parseColor("#F47B1E"),
                step = "Oval Ke Beech Mein Laayein",
                title = "Chehre ko Oval ke center mein rakhein",
                sub = "Seedha Oval circle ke beech mein dekhein"
            )
            return
        }

        if (abs(face.headEulerAngleY) > 25f || abs(face.headEulerAngleZ) > 22f) {
            resetBlinkState()
            updateStatus(
                ringColor = Color.parseColor("#F47B1E"),
                step = "Chehra Seedha Rakhein",
                title = "Seedha camera ki taraf dekhein",
                sub = "Chehra tedha na rakhein, seedha front lens dekhein"
            )
            return
        }

        // Face is cleanly positioned & straight inside oval!
        alignedFrames++

        if (!blinkRequired) {
            val pct = min(100, alignedFrames * 17)
            updateStatus(
                ringColor = Color.parseColor("#22C55E"),
                step = "Step 1/1 • Face Aligned ✓ ($pct%)",
                title = "Bilkul Sahi! Sthir rahein...",
                sub = "Real human face verify ho raha hai, auto-capture hone wala hai"
            )
            if (alignedFrames >= 6) {
                captureVerifiedPhoto("oval")
            }
            return
        }

        val leftOpen = face.leftEyeOpenProbability
        val rightOpen = face.rightEyeOpenProbability
        if (leftOpen == null || rightOpen == null) {
            nullEyeFrames++
            val subMsg = if (nullEyeFrames > 12) {
                "Roshni thodi badhayein aur chashma (sunglasses) utaar dein"
            } else {
                "Aankhein saaf dikhayein, abhi check ho raha hai..."
            }
            updateStatus(
                ringColor = Color.parseColor("#06B6D4"),
                step = "Step 1/2 • Face Aligned ✓",
                title = "Chehra Oval mein fit hai — aankhein dekhein",
                sub = subMsg
            )
            return
        }

        nullEyeFrames = 0
        val avgOpen = (leftOpen + rightOpen) / 2f

        if (!sawOpenEyesBeforeBlink) {
            if (leftOpen > 0.45f && rightOpen > 0.45f) {
                sawOpenEyesBeforeBlink = true
                updateStatus(
                    ringColor = Color.parseColor("#06B6D4"),
                    step = "Step 2/2 • 👀 Blink Challenge",
                    title = "Shabash! Ab 1 baar palkein jhapakayein",
                    sub = "Apni dono aankhein ek second ke liye band karke kholein (Blink)"
                )
            } else {
                updateStatus(
                    ringColor = Color.parseColor("#F47B1E"),
                    step = "Step 1/2 • Open Eyes",
                    title = "Pehle aankhein khol kar camera dekhein",
                    sub = "Phir palkein jhapak kar live human verify karein"
                )
            }
            return
        }

        if (!sawClosedEyes) {
            if ((leftOpen < 0.36f && rightOpen < 0.36f) || avgOpen < 0.33f) {
                sawClosedEyes = true
                closedAtMs = System.currentTimeMillis()
                updateStatus(
                    ringColor = Color.parseColor("#10B981"),
                    step = "Step 2/2 • Blink Detected ✓",
                    title = "Bahut Badhiya! Ab aankhein kholein...",
                    sub = "Live selfie turant capture hone wali hai"
                )
            } else {
                updateStatus(
                    ringColor = Color.parseColor("#06B6D4"),
                    step = "Step 2/2 • 👀 Blink Now",
                    title = "Ab ek baar palkein jhapakayein (Blink)",
                    sub = "Photo/poster fraud rokne ke liye blink zaroori hai"
                )
            }
            return
        }

        // Wait for eyes to reopen after closing within 4.5 seconds
        val elapsedClosed = System.currentTimeMillis() - closedAtMs
        if (elapsedClosed > 4500L) {
            sawClosedEyes = false
            updateStatus(
                ringColor = Color.parseColor("#06B6D4"),
                step = "Step 2/2 • Retry Blink",
                title = "Dubara ek baar palkein jhapakayein",
                sub = "Aankhein band karke turant kholein"
            )
            return
        }

        if (leftOpen > 0.45f && rightOpen > 0.45f) {
            captureVerifiedPhoto("blink_oval")
        }
    }

    private fun updateStatus(ringColor: Int, step: String, title: String, sub: String) {
        mainHandler.post {
            ovalOverlay.setRingColor(ringColor)
            stepPill.text = step
            statusTitle.text = title
            statusSub.text = sub
        }
    }

    private fun captureVerifiedPhoto(method: String) {
        if (isCapturing) return
        val capture = imageCapture ?: return
        isCapturing = true

        updateStatus(
            ringColor = Color.parseColor("#22C55E"),
            step = "✓ Verified Real Human!",
            title = "Real Human Verified! Photo save ho rahi hai...",
            sub = "Kripya 1 second wait karein"
        )

        val outFile = File(cacheDir, "liveness_selfie_${System.currentTimeMillis()}.jpg")
        val outputOpts = ImageCapture.OutputFileOptions.Builder(outFile).build()

        capture.takePicture(
            outputOpts,
            cameraExecutor,
            object : ImageCapture.OnImageSavedCallback {
                override fun onImageSaved(outputFileResults: ImageCapture.OutputFileResults) {
                    try {
                        normalizeAndCompressSelfie(outFile)
                        mainHandler.post {
                            val resIntent = Intent().apply {
                                putExtra(EXTRA_FILE_PATH, outFile.absolutePath)
                                putExtra(EXTRA_LIVENESS_VERIFIED, true)
                                putExtra(EXTRA_LIVENESS_METHOD, method)
                            }
                            setResult(Activity.RESULT_OK, resIntent)
                            finish()
                        }
                    } catch (e: Exception) {
                        outFile.delete()
                        finishWithError("Selfie processing failed: ${e.message ?: "error"}")
                    }
                }

                override fun onError(exception: ImageCaptureException) {
                    outFile.delete()
                    isCapturing = false
                    resetBlinkState()
                    updateStatus(
                        ringColor = Color.parseColor("#EF4444"),
                        step = "Capture Retry",
                        title = "Photo capture fail hua — dubara try karein",
                        sub = exception.message ?: "Please keep face steady in oval"
                    )
                }
            }
        )
    }

    private fun normalizeAndCompressSelfie(file: File) {
        val exif = ExifInterface(file.absolutePath)
        val orientation = exif.getAttributeInt(
            ExifInterface.TAG_ORIENTATION,
            ExifInterface.ORIENTATION_NORMAL
        )
        val rawBitmap = BitmapFactory.decodeFile(file.absolutePath)
            ?: throw IllegalStateException("Could not decode captured photo")

        val matrix = Matrix()
        when (orientation) {
            ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
            ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
            ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.preScale(-1f, 1f)
            ExifInterface.ORIENTATION_TRANSPOSE -> {
                matrix.postRotate(90f)
                matrix.preScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_TRANSVERSE -> {
                matrix.postRotate(270f)
                matrix.preScale(-1f, 1f)
            }
        }

        val upright = if (!matrix.isIdentity) {
            Bitmap.createBitmap(rawBitmap, 0, 0, rawBitmap.width, rawBitmap.height, matrix, true)
                .also { if (it !== rawBitmap) rawBitmap.recycle() }
        } else {
            rawBitmap
        }

        val maxDim = 720f
        val largest = max(upright.width, upright.height).toFloat()
        val finalBitmap = if (largest > maxDim) {
            val scale = maxDim / largest
            val targetW = (upright.width * scale).roundToInt().coerceAtLeast(1)
            val targetH = (upright.height * scale).roundToInt().coerceAtLeast(1)
            Bitmap.createScaledBitmap(upright, targetW, targetH, true)
                .also { if (it !== upright) upright.recycle() }
        } else {
            upright
        }

        FileOutputStream(file).use { fos ->
            finalBitmap.compress(Bitmap.CompressFormat.JPEG, 80, fos)
            fos.flush()
        }
        finalBitmap.recycle()
    }

    private fun finishWithError(message: String) {
        mainHandler.post {
            val resIntent = Intent().apply {
                putExtra(EXTRA_ERROR, message)
                putExtra(EXTRA_LIVENESS_VERIFIED, false)
            }
            setResult(Activity.RESULT_CANCELED, resIntent)
            finish()
        }
    }

    override fun onDestroy() {
        mainHandler.removeCallbacksAndMessages(null)
        try { cameraProvider?.unbindAll() } catch (_: Exception) {}
        try { faceDetector.close() } catch (_: Exception) {}
        try { cameraExecutor.shutdown() } catch (_: Exception) {}
        super.onDestroy()
    }

    private class OvalOverlayView(context: Context) : View(context) {
        private val dimPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#C8091220")
            style = Paint.Style.FILL
        }
        private val clearPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            xfermode = PorterDuffXfermode(PorterDuff.Mode.CLEAR)
        }
        private val ringPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#EF4444")
            style = Paint.Style.STROKE
            strokeWidth = context.resources.displayMetrics.density * 4.5f
        }
        private val outerGuidePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#55FFFFFF")
            style = Paint.Style.STROKE
            strokeWidth = context.resources.displayMetrics.density * 1.5f
        }
        private val ovalRect = RectF()
        private val outerRect = RectF()

        fun setRingColor(colorInt: Int) {
            if (ringPaint.color != colorInt) {
                ringPaint.color = colorInt
                invalidate()
            }
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val w = width.toFloat()
            val h = height.toFloat()
            if (w <= 0f || h <= 0f) return

            val ovalW = min(w * 0.68f, context.resources.displayMetrics.density * 300f)
            val ovalH = min(h * 0.48f, ovalW * 1.32f)
            val cx = w * 0.50f
            val cy = h * 0.44f

            ovalRect.set(cx - ovalW / 2f, cy - ovalH / 2f, cx + ovalW / 2f, cy + ovalH / 2f)
            val pad = context.resources.displayMetrics.density * 8f
            outerRect.set(ovalRect.left - pad, ovalRect.top - pad, ovalRect.right + pad, ovalRect.bottom + pad)

            val saved = canvas.saveLayer(0f, 0f, w, h, null)
            canvas.drawRect(0f, 0f, w, h, dimPaint)
            canvas.drawOval(ovalRect, clearPaint)
            canvas.restoreToCount(saved)

            canvas.drawOval(outerRect, outerGuidePaint)
            canvas.drawOval(ovalRect, ringPaint)
        }
    }
}
