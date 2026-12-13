import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart' show FlutterQuillLocalizations;
import 'package:newmsdcarcheive/controller/admin/admin_configuration_controller.dart';
import 'package:newmsdcarcheive/controller/admin/import_signatures_controller.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_sader.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';
import 'package:newmsdcarcheive/controller/import_export_controller_sader.dart';
import 'package:newmsdcarcheive/controller/import_export_controller_wared.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_wared.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_wared_secondary.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_sader.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_sader_archive.dart';
import 'package:newmsdcarcheive/controller/theme_controller.dart';
import 'package:newmsdcarcheive/controller/commander_settings_controller.dart';
import 'core/api/dio_helper.dart';
import 'core/database/db_seeder.dart';
import 'core/services/app_settings_service.dart';
import 'core/services/connection_service.dart';
import 'core/sync/document_download_queue.dart';
import 'core/sync/document_sync_orchestrator.dart';
import 'core/sync/inbox_poll_service.dart';
import 'core/sync/pending_server_sync_service.dart';
import 'core/utils/console_filter.dart';
import 'package:newmsdcarcheive/view/widgets/common/connection_status_frame.dart';
import 'routes.dart';
import 'package:newmsdcarcheive/core/constant/themes.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:video_player_win/video_player_win_plugin.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'core/commitments/commitment_reminder_service.dart';
import 'core/notes/note_reminder_service.dart';
import 'core/services/services.dart';
import 'package:flutter/services.dart';
import 'package:device_preview/device_preview.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

void main() async {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    ConsoleFilter.init();

    if (!kIsWeb && Platform.isWindows) {
      WindowsVideoPlayer.registerWith();
    }

    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);

    // 1. تهيئة الـ services الأساسية (SharedPreferences + SQLite)
    await initialServices();

    // 1b. تحميل المظهر مبكراً (للـ native splash + SystemChrome)
    await Get.putAsync(() => ThemeController().init(), permanent: true);
    _applySystemChromeForTheme(Get.find<ThemeController>().themeMode.value);

    // 2. تهيئة Dio (مع دعم شهادة CA الداخلية)
    await DioHelper.init();

    // 3. خدمة رفع المعلق قبل مراقبة الاتصال
    Get.put(PendingServerSyncService(), permanent: true);

    // 4. تهيئة ConnectionService — يحدد الـ mode ويسجّل IApiService المناسب
    await Get.putAsync(() => ConnectionService().init(), permanent: true);
    Get.put(AppSettingsService(), permanent: true);

    // 4b. خدمات المزامنة والتحميل في الخلفية
    Get.put(DocumentDownloadQueue(), permanent: true);
    Get.put(DocumentSyncOrchestrator(), permanent: true);
    Get.put(InboxPollService(), permanent: true);
    await Get.putAsync(
      () => CommitmentReminderService().init(),
      permanent: true,
    );
    // منبّهات الملاحظات (بعد خدمة الالتزامات لأنها اللي بتهيّئ الإشعارات).
    await Get.putAsync(
      () => NoteReminderService().init(),
      permanent: true,
    );
    // 4. بذر قاعدة البيانات المحلية
    final seeder = DbSeeder();
    // await SqlDb().deleteDatabase();
    await seeder.seedUsers();
    await seeder.seedSecurity();
    await seeder.seedPriority();
    await seeder.seedRanks();

    // 5. تسجيل الـ controllers
    Get.put(InboxControllerWared());
    Get.put(InboxControllerWaredNoBriefing());
    Get.put(InboxControllerWaredArchive());
    Get.put(InboxControllerWaredDirectionBranch());
    Get.put(InboxControllerSader());
    Get.put(InboxControllerSaderArchive());
    final docControllerWared = Get.put(DocumentDetailsControllerWared());
    Get.put(DocumentDetailsControllerSader());
    Get.put(AdminConfigurationController());
    Get.put(ImportExportControllerWared());
    Get.put(ImportExportControllerSader());
    Get.put(CommanderSettingsController());
    Get.put(ImportSignaturesController());

    // Load manager level at app startup
    await docControllerWared.getManagerLevel();

    runApp(const MyApp());
  }, (error, stack) {
    ConsoleFilter.handleZoneError(error, stack);
  }, zoneSpecification: ZoneSpecification(
    print: (self, parent, zone, line) {
      if (ConsoleFilter.shouldSuppress(line)) return;
      parent.print(zone, line);
    },
  ));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(390, 845),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (context, child) {
        final ThemeController themeController = Get.find<ThemeController>();
        return Obx(() {
          return GetMaterialApp(
            useInheritedMediaQuery: true,
            scaffoldMessengerKey: rootScaffoldMessengerKey,
            // locale: DevicePreview.locale(context),
            builder: (context, child) {
              final framedChild = ConnectionStatusFrame(
                child: child ?? const SizedBox.shrink(),
              );
              return DevicePreview.appBuilder(context, framedChild);
            },
            debugShowCheckedModeBanner: false,
            locale: const Locale("ar"),
            supportedLocales: const [
              Locale("ar"),
              Locale("en"),
            ],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
              FlutterQuillLocalizations.delegate,
            ],
            scrollBehavior: const AppScrollBehavior(),
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: themeController.themeMode.value,
            getPages: routes,
            initialRoute: '/',
          );
        });
      },
    );
  }
}

class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };
}

//comment

void _applySystemChromeForTheme(ThemeMode mode) {
  if (mode == ThemeMode.dark) {
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Color(0xFF002B46),
      systemNavigationBarColor: Color(0xFF002B46),
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarIconBrightness: Brightness.light,
    ));
  }
}
