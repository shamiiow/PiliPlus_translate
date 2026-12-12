-keep class com.example.piliplus.AndroidHelper { public *; }
-keep class com.example.piliplus.AndroidHelper$ToDart { public *; }

# ML Kit (traduction) : ne pas renommer/supprimer, découverte par réflexion
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_** { *; }
-keep class com.google.android.gms.common.** { *; }
-keep class com.google.firebase.components.** { *; }
-keep class com.google_mlkit_translation.** { *; }
-keep class com.google_mlkit_commons.** { *; }
-dontwarn com.google.mlkit.**
