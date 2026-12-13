import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/database/wared_inbox_scope.dart';
import 'package:newmsdcarcheive/view/screen/inbox_page_wared.dart';

class InboxPageWaredNoBriefing extends StatelessWidget {
  const InboxPageWaredNoBriefing({super.key});

  @override
  Widget build(BuildContext context) {
    return const InboxPageWared(source: WaredInboxSource.noBriefing);
  }
}
