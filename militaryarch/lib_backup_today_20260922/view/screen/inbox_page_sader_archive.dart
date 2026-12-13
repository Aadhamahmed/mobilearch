import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/database/sader_inbox_scope.dart';
import 'package:newmsdcarcheive/view/screen/inbox_page_sader.dart';

class InboxPageSaderArchive extends StatelessWidget {
  const InboxPageSaderArchive({super.key});

  @override
  Widget build(BuildContext context) {
    return const InboxPageSader(source: SaderInboxSource.archive);
  }
}
