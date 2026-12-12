-keep class com.example.piliplus.AndroidHelper { public *; }
-keep class com.example.piliplus.AndroidHelper$ToDart { public *; }

# ML Kit (traduction) : ne pas renommer/supprimer, découverte par réflexion
-keep class com.google.mlkit.** { *; }
-keep class com.google_mlkit_translation.** { *; }
-keep class com.google_mlkit_commons.** { *; }
-keep class * implements com.google.firebase.components.ComponentRegistrar { *; }
-dontwarn com.google.mlkit.**
-dontwarn com.google.android.gms.**
-dontwarn com.google.firebase.**
