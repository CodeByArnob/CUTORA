# Keep ONNX Runtime Java/JNI classes intact (native JNI looks up constructors & methods by name)
-keep class ai.onnxruntime.** { *; }
-dontwarn ai.onnxruntime.**

# Keep CUTORA native classes
-keep class com.arnobrazz.cutora.** { *; }
