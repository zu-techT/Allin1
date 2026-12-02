# Keep Firebase & ML Kit ComponentRegistrars and constructors during R8 minification
-keep class * implements com.google.firebase.components.ComponentRegistrar {
    public <init>();
}
-keep class com.google.mlkit.** { *; }
-dontwarn com.google.mlkit.**
-keep class com.google.mlkit.vision.text.** { *; }
-dontwarn com.google.mlkit.vision.text.**
-keep class com.google.android.gms.internal.mlkit_vision_face.** { *; }
-dontwarn com.google.android.gms.internal.mlkit_vision_face.**
-keep class com.google.android.gms.internal.mlkit_vision_text_common.** { *; }
-dontwarn com.google.android.gms.internal.mlkit_vision_text_common.**
-keep class com.google.android.libraries.vision.visionkit.** { *; }
-dontwarn com.google.android.libraries.vision.visionkit.**
-keep class androidx.camera.** { *; }
-dontwarn androidx.camera.**
-keepclasseswithmembernames class * {
    native <methods>;
}
