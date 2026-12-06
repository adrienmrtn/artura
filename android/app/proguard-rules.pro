# kotlinx.serialization
-keepattributes *Annotation*, InnerClasses
-dontnote kotlinx.serialization.**
-keep,includedescriptorclasses class com.vikstudios.artura.**$$serializer { *; }
-keepclassmembers class com.vikstudios.artura.** {
    *** Companion;
}
-keepclasseswithmembers class com.vikstudios.artura.** {
    kotlinx.serialization.KSerializer serializer(...);
}

# Credential Manager (Google sign-in). The Google Play services provider is found by its class name at run
# time, so R8 cannot see it is used and may remove it from the release build: sign-in then fails on every
# phone installed from Google Play, while debug builds (not shrunk) work. Rule given by Android's documentation.
-if class androidx.credentials.CredentialManager
-keep class androidx.credentials.playservices.** {
  *;
}
