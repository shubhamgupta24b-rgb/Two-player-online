# R8 keep rules, narrowed in code33 so R8 can optimise the app, Flutter, Play services and
# the ad SDKs. Flutter, Google Mobile Ads, UMP, Unity Ads and LevelPlay ship their own
# consumer rules; only what they miss is kept here. (Previous broad rules that kept every
# class of gms / ads / ironsource / unity3d / io.flutter / androidx.lifecycle were removed:
# blanket "keep everything" rules switch off R8 optimisation and shrinking for those libraries.)
# Original file: see Desktop\RivalRoom\backup_code33_*\android__app__proguard-rules.pro.bak_*

-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod,Exceptions,SourceFile,LineNumberTable

# ---- Flutter ----
# The generated registrant instantiates every plugin by name.
-keep class io.flutter.plugins.GeneratedPluginRegistrant { *; }
-dontwarn io.flutter.embedding.**
# Flutter references the Play Core deferred-components API and window extensions it
# does not ship; they are optional at runtime.
-dontwarn com.google.android.play.core.**
-dontwarn androidx.window.extensions.**
-dontwarn androidx.window.sidecar.**

# ---- App ----
# MainActivity is named in the manifest (the app has no other Java/Kotlin classes).
-keep class com.shubhamgupta.partygames.MainActivity { *; }

# ---- package:jni (dart_lang jni plugin) is called from native code by name ----
-keep class com.github.dart_lang.jni.** { *; }
-dontwarn com.github.dart_lang.jni.**

# ---- Google Mobile Ads / UMP / Play services ----
# Kept via their consumer rules. Only suppress warnings for optional references.
-dontwarn com.google.android.gms.**
-dontwarn com.google.ads.**
-dontwarn com.google.android.ump.**

# JavaScript bridges (webview_flutter, ad SDKs) are found by annotation.
-keepclassmembers class * { @android.webkit.JavascriptInterface <methods>; }

# ---- Unity LevelPlay (ironSource) + Unity Ads adapter ----
# LevelPlay creates the network adapters by class name.
-keep class com.ironsource.adapters.** { *; }
-dontwarn com.ironsource.**
-dontwarn com.unity3d.**
-dontwarn com.aura.**

-dontwarn javax.annotation.**
-dontwarn org.jetbrains.annotations.**
