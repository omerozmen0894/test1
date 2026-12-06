# WorkManager (a dependency of Google Mobile Ads) creates its Room database by
# reflection. R8 full mode removed the generated constructor, so 1.4.0 (70)
# crashed at launch with "Failed to create an instance of
# androidx.work.impl.WorkDatabase". Keep the constructors of Room databases.
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
