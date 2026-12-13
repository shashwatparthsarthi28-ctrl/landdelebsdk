import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:wakelock_plus/wakelock_plus.dart';

// ====== SETTINGS ======
// Dono phones me topic SAME hota hai (ye already same APK hai, to auto same).
// Kuch unique rakho taaki koi aur na bhej sake.
const kTopic = 'shashwat_prank_7391_xk';
// Lock karne ka option kholne ka PIN
const kPin = '1111';
// Kitne seconds tak lock rahega (86400 = 1440 minute)
const kLockSeconds = 86400;
// =======================

const kBase = 'https://ntfy.sh/';
const _pin = MethodChannel('prank/lock');

Future<void> nativePin(bool on) async {
  try {
    await _pin.invokeMethod(on ? 'start' : 'stop');
  } catch (_) {}
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PrankApp());
}

class PrankApp extends StatelessWidget {
  const PrankApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(useMaterial3: true),
        home: const ModePicker(),
      );
}

// ---------------- MODE PICKER ----------------
class ModePicker extends StatelessWidget {
  const ModePicker({super.key});

  Future<void> openController(BuildContext context) async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('PIN daalo'),
        content: TextField(
          controller: c,
          obscureText: true,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'PIN'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, c.text == kPin),
              child: const Text('OK')),
        ],
      ),
    );
    if (!context.mounted) return;
    if (ok == true) {
      Navigator.push(
          context, MaterialPageRoute(builder: (_) => const Controller()));
    } else if (ok == false && c.text.isNotEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Galat PIN')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('SYSTEM TOOLS',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 26, letterSpacing: 4)),
              const SizedBox(height: 40),
              FilledButton(
                onPressed: () => openController(context),
                child: const Padding(
                    padding: EdgeInsets.all(14),
                    child: Text('Lock karo (PIN chahiye)')),
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const Receiver())),
                child: const Padding(
                    padding: EdgeInsets.all(14),
                    child: Text('Is phone ko lock hone do')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------- CONTROLLER ----------------
class Controller extends StatefulWidget {
  const Controller({super.key});
  @override
  State<Controller> createState() => _ControllerState();
}

class _ControllerState extends State<Controller> {
  String status = 'Ready';

  Future<void> send() async {
    setState(() => status = 'Bhej raha hoon...');
    try {
      final r = await http
          .post(Uri.parse('$kBase$kTopic'), body: 'LOCK')
          .timeout(const Duration(seconds: 8));
      setState(() => status = r.statusCode == 200
          ? 'Lock signal bhej diya ✅ (2 min me khud khulega)'
          : 'Error ${r.statusCode}');
    } catch (e) {
      setState(() => status = 'Internet check karo ❌');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Controller')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 240,
              height: 240,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  shape: const CircleBorder(),
                  backgroundColor: Colors.green.shade800,
                ),
                onPressed: send,
                child: const Text('LOCK',
                    style: TextStyle(fontSize: 34, color: Colors.white)),
              ),
            ),
            const SizedBox(height: 32),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(status, textAlign: TextAlign.center),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------- RECEIVER ----------------
class Receiver extends StatefulWidget {
  const Receiver({super.key});
  @override
  State<Receiver> createState() => _ReceiverState();
}

class _ReceiverState extends State<Receiver> {
  bool hacked = false;
  late int lastTime = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  Timer? timer;
  Timer? autoTimer;
  DateTime until = DateTime.now();

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable(); // screen off na ho
    timer = Timer.periodic(const Duration(seconds: 2), (_) => poll());
  }

  Future<void> poll() async {
    if (hacked) return; // lock ke dauran naya signal ignore
    try {
      final r = await http
          .get(Uri.parse('$kBase$kTopic/json?poll=1&since=$lastTime'))
          .timeout(const Duration(seconds: 5));
      bool got = false;
      for (final line in const LineSplitter().convert(r.body)) {
        if (line.trim().isEmpty) continue;
        final m = jsonDecode(line);
        if (m['event'] != 'message') continue;
        final t = m['time'] as int;
        if (t >= lastTime) lastTime = t + 1;
        if ((m['message'] as String).trim() == 'LOCK') got = true;
      }
      if (got) lockNow();
    } catch (_) {}
  }

  void lockNow() {
    if (hacked || !mounted) return;
    setState(() {
      hacked = true;
      until = DateTime.now().add(const Duration(seconds: kLockSeconds));
    });
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    WakelockPlus.enable();
    nativePin(true);
    autoTimer?.cancel();
    autoTimer = Timer(const Duration(seconds: kLockSeconds), unlock);
  }

  void unlock() {
    if (!mounted) return;
    nativePin(false);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    lastTime = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 1;
    setState(() => hacked = false);
  }

  @override
  void dispose() {
    autoTimer?.cancel();
    timer?.cancel();
    nativePin(false);
    WakelockPlus.disable();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !hacked,
      child: hacked
          ? HackScreen(until: until)
          : const Scaffold(
              body: Center(
                child: Text('Signal ka intezaar...\n(app khula rakho)',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white54)),
              ),
            ),
    );
  }
}

// ---------------- HACK SCREEN ----------------
class HackScreen extends StatefulWidget {
  final DateTime until;
  const HackScreen({super.key, required this.until});
  @override
  State<HackScreen> createState() => _HackScreenState();
}

class _HackScreenState extends State<HackScreen> {
  Timer? tick;

  @override
  void initState() {
    super.initState();
    tick = Timer.periodic(
        const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    tick?.cancel();
    super.dispose();
  }

  String remaining() {
    final s = widget.until.difference(DateTime.now()).inSeconds;
    final r = s < 0 ? 0 : s;
    return '${(r ~/ 60).toString().padLeft(2, '0')}:${(r % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset('assets/hacked.png', fit: BoxFit.cover),
          Positioned(
            left: 0,
            right: 0,
            bottom: 36,
            child: Text(
              remaining(),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF22FF66),
                fontSize: 22,
                letterSpacing: 6,
                fontFamily: 'monospace',
              ),
            ),
          ),
          // saari touch block
          const AbsorbPointer(child: SizedBox.expand()),
        ],
      ),
    );
  }
}
