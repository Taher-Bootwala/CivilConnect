# Keep Flutter core, Supabase, Google account picker & reflection-based plugins intact under R8
-keep class io.flutter.** { *; }
-keep class io.github.jan.supabase.** { *; }
-keep class com.example.civilhand.** { *; }
-dontwarn java.lang.invoke.StringConcatFactory
