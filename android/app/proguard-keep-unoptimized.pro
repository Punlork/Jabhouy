# AGP 9 no longer accepts proguard-android.txt, whose only difference from
# proguard-android-optimize.txt is -dontoptimize. Keeping that flag here means
# release builds shrink exactly as they did on AGP 8. Turning R8 optimizations
# on is a separate change that needs its own release testing.
-dontoptimize
