import 'package:flutter/material.dart';
import '../services/app_update_service.dart';

class StartupUpdateWrapper extends StatefulWidget {
  final Widget child;
  const StartupUpdateWrapper({super.key, required this.child});

  @override
  State<StartupUpdateWrapper> createState() => _StartupUpdateWrapperState();
}

class _StartupUpdateWrapperState extends State<StartupUpdateWrapper> {
  final AppUpdateService _updateService = AppUpdateService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _updateService.showUpdateDialogIfNeeded(context);
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
