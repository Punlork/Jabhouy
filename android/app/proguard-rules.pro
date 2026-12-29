# WorkManager opens its Room database at app start (androidx.startup), and Room
# creates WorkDatabase_Impl through its no-argument constructor by reflection.
# With AGP 9's R8 that constructor was removed, so every release build crashed
# on open with NoSuchMethodException: WorkDatabase_Impl.<init>. Keep the
# constructor of every generated Room database.
-keep class * extends androidx.room.RoomDatabase { <init>(); }

# Offline voice: both libraries read these classes by name from native code.
-keep class com.k2fsa.sherpa.onnx.** { *; }
-keep class ai.onnxruntime.** { *; }
-dontwarn ai.onnxruntime.**
