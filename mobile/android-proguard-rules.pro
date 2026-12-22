# R8 keep rules for the Flutter engine and plugins so MethodChannels,
# ads, webview, and shared_preferences keep working after shrinking.
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.**  { *; }
-keep class io.flutter.util.**  { *; }
-keep class io.flutter.view.**  { *; }
-keep class io.flutter.**  { *; }
-keep class io.flutter.plugins.**  { *; }
-dontwarn io.flutter.embedding.**

# WebView (webview_flutter)
-keep class io.flutter.plugins.webviewflutter.** { *; }
-dontwarn io.flutter.plugins.webviewflutter.**

# Google Mobile Ads (AdMob)
-keep class com.google.android.gms.ads.** { *; }
-dontwarn com.google.android.gms.ads.**

# Socket.IO (socket_io_client)
-keep class io.socket.** { *; }
-dontwarn io.socket.**

# Shared Preferences
-keep class io.flutter.plugins.sharedpreferences.** { *; }
-dontwarn io.flutter.plugins.sharedpreferences.**

# Keep the app's own MainActivity and entry points.
-keep class com.shubhamgupta.partygames.MainActivity { *; }
-keep class com.example.multiplayer_game.MainActivity { *; }

# ---- Added with R8 enabled (minify + shrinkResources) ----
# Reflection, generics and annotations used by plugins and Play services.
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod,Exceptions,SourceFile,LineNumberTable

# Everything in the app's own package (MethodChannel handlers, Application class).
-keep class com.shubhamgupta.partygames.** { *; }

# Generated plugin registrant (instantiates every plugin by name).
-keep class io.flutter.plugins.GeneratedPluginRegistrant { *; }

# package:jni (dart_lang jni plugin) is called from native code by name.
-keep class com.github.dart_lang.jni.** { *; }
-dontwarn com.github.dart_lang.jni.**

# Google Mobile Ads / Play services: ad adapters, ad activity, user messaging (consent).
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.android.gms.**
-keep class com.google.android.ump.** { *; }
-dontwarn com.google.android.ump.**
-keep class com.google.ads.** { *; }
-dontwarn com.google.ads.**
-keep public class com.google.android.gms.common.internal.safeparcel.SafeParcelable { public static final *** NULL; }
-keepnames class * implements android.os.Parcelable
-keepclassmembers class * implements android.os.Parcelable { public static final ** CREATOR; }

# WebView JavaScript bridges (webview_flutter, ads) are found by annotation.
-keepclassmembers class * { @android.webkit.JavascriptInterface <methods>; }

# Flutter references the Play Core deferred-components API and window extensions it
# does not ship; they are optional at runtime.
-dontwarn com.google.android.play.core.**
-dontwarn androidx.window.extensions.**
-dontwarn androidx.window.sidecar.**

# AndroidX lifecycle/startup are created by name from the manifest.
-keep class androidx.lifecycle.** { *; }
-keep class androidx.startup.** { *; }
-dontwarn javax.annotation.**
-dontwarn org.jetbrains.annotations.**

# ---- Unity LevelPlay (ironSource) mediation ----
-keep class com.ironsource.** { *; }
-dontwarn com.ironsource.**
-keep class com.unity3d.mediation.** { *; }
-dontwarn com.unity3d.mediation.**
-keep class com.unity3d.ads.** { *; }
-dontwarn com.unity3d.ads.**
-keep class com.unity3d.services.** { *; }
-dontwarn com.unity3d.services.**
-keep class com.unity3d.scar.** { *; }
-dontwarn com.unity3d.scar.**
-keep class com.aura.** { *; }
-dontwarn com.aura.**
