# ONNX Runtime JNI sınıflarını R8/ProGuard küçültmesinden koru
-keep class ai.onnxruntime.** { *; }
-dontwarn ai.onnxruntime.**
-keep class com.masicai.flutter_onnxruntime.** { *; }
