import 'package:flutter/material.dart';
import 'package:yunjihuiyi_meeting/theme.dart';
import 'pages/login.dart';
import 'services/remote_config.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await RemoteConfig.instance.init();
  } catch (_) {
    // 初始化失败时保留内置默认值，不阻塞启动
  }

  runApp(const YunjihuiyiMeetingApp());
}

class YunjihuiyiMeetingApp extends StatelessWidget {
  //
  const YunjihuiyiMeetingApp({
    super.key,
  });

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: '云际听悟',
        theme: MeetingTheme().buildThemeData(context),
        home: const LoginPage(),
      );
}
