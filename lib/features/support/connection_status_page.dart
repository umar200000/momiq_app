import 'package:flutter/material.dart';
import '../../core/config/app_environment.dart';
import '../customer/data/customer_api.dart';
import '../listings/presentation/listing_style.dart' show lt;

class ConnectionStatusPage extends StatefulWidget {
  const ConnectionStatusPage({super.key, required this.api});
  final CustomerApi api;
  @override
  State<ConnectionStatusPage> createState() => _ConnectionStatusState();
}

class _ConnectionStatusState extends State<ConnectionStatusPage> {
  Map<String, dynamic>? health;
  bool busy = false, failed = false;
  final session = CustomerApi.sessionVersion;
  Future<void> check() async {
    if (busy) return;
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      final result = await widget.api.request('GET', '/health');
      AppEnvironment.current.validateHealth(result);
      if (mounted && session == CustomerApi.sessionVersion) {
        setState(() => health = result);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          failed = true;
          health = null;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void initState() {
    super.initState();
    check();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        lt(
          'Ilova va ulanish',
          'App and connection',
          'Приложение и подключение',
        ),
      ),
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Momiq · net.momiq.app'),
        const Text(
          'Build: ${String.fromEnvironment('MOMIQ_BUILD_ID', defaultValue: 'development')}',
        ),
        Text('Muhit: ${AppEnvironment.current.name}'),
        Text('API: ${widget.api.baseUrl}'),
        if (busy) const LinearProgressIndicator(),
        if (health != null) ...[
          Text(
            lt(
              'Backendga ulangan',
              'Connected to backend',
              'Подключено к серверу',
            ),
          ),
          Text('Instance: ${health!['instanceId'] ?? '—'}'),
          Text('Server release: ${health!['releaseSha'] ?? 'local checkout'}'),
        ],
        if (failed)
          Text(
            lt(
              'Backendga ulanib bo‘lmadi. Lokal sinovda backend ishga tushganini va emulatorning shu API manziliga ulanishini tekshiring. Hisobingiz saqlangan.',
              'Backend unavailable. For local testing, check that the server is running and the emulator can reach this API. Your account is retained.',
              'Сервер недоступен. Для локального теста проверьте запуск сервера и доступ эмулятора к этому API. Учётная запись сохранена.',
            ),
          ),
        TextButton(
          onPressed: busy ? null : check,
          child: Text(lt('Qayta tekshirish', 'Check again', 'Проверить снова')),
        ),
      ],
    ),
  );
}
