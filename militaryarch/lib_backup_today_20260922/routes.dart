import 'package:get/get_navigation/src/routes/get_route.dart';
import 'package:newmsdcarcheive/bindings/main_page_binding.dart';
import 'package:newmsdcarcheive/view/screen/inbox_page_wared.dart';
import 'package:newmsdcarcheive/view/screen/login_page.dart';
import 'package:newmsdcarcheive/view/screen/main_page.dart';
import 'package:newmsdcarcheive/view/screen/splash_page.dart';
import 'package:newmsdcarcheive/view/screen/welcome_page.dart';

import 'core/constant/routes.dart';
import 'core/middleware/midleware.dart';

List<GetPage<dynamic>>? routes = [
  GetPage(
      name: "/", page: () => const Splashpage(), middlewares: [MyMiddleWare()]),
  GetPage(
    name: AppRoute.mainpage,
    page: () => const Mainpage(),
    binding: MainPageBinding(),
  ),
  GetPage(name: AppRoute.login, page: () => const Loginpage()),
  GetPage(name: AppRoute.splash, page: () => const Splashpage()),
  GetPage(name: AppRoute.welcomepage, page: () => const Welcomepage()),
  GetPage(name: AppRoute.inbox, page: () => const InboxPageWared()),
];
