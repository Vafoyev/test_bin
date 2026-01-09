import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(primarySwatch: Colors.blue, useMaterial3: true),
      home: const EspFlasherSimple(),
    );
  }
}

class EspFlasherSimple extends StatefulWidget {
  const EspFlasherSimple({super.key});

  @override
  State<EspFlasherSimple> createState() => _EspFlasherSimpleState();
}

class _EspFlasherSimpleState extends State<EspFlasherSimple> {
  // O'zgaruvchilar
  List<String> _ports = [];
  String? _selectedPort;
  final TextEditingController _pathController = TextEditingController();

  String _logs = "Dastur tayyor. COM port va bin faylni tanlang.";
  bool _isFlashing = false;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _getWindowsPorts(); // Dastur ochilganda portlarni qidirish
  }

  // 1. WINDOWSDAN PORTLARNI SPROSIiz OLISH (DLL KERAK EMAS)
  Future<void> _getWindowsPorts() async {
    setState(() => _ports = []);
    try {
      // Powershell orqali so'raymiz - bu eng ishonchli usul
      final result = await Process.run('powershell', ['[System.IO.Ports.SerialPort]::GetPortNames()']);
      if (result.exitCode == 0) {
        final output = result.stdout.toString().trim();
        if (output.isNotEmpty) {
          final portList = output.split(RegExp(r'\s+'));
          setState(() {
            _ports = portList;
            if (_ports.isNotEmpty) _selectedPort = _ports.first;
          });
        }
      }
    } catch (e) {
      _addLog("Portlarni aniqlashda xato: $e");
    }
  }

  void _addLog(String text) {
    if (!mounted) return;
    setState(() => _logs += "\n$text");
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  // 2. TAYYORLASH VA YOZISH
  Future<void> _startFlashing() async {
    if (_selectedPort == null) {
      _addLog("⚠️ Iltimos, Portni tanlang!");
      return;
    }
    if (_pathController.text.isEmpty) {
      _addLog("⚠️ .bin fayl yo'lini kiriting!");
      return;
    }

    setState(() {
      _isFlashing = true;
      _logs = "Jarayon boshlandi...\nTayyorlanmoqda...";
    });

    try {
      // esptool.exe ni tayyorlash
      final directory = await getApplicationDocumentsDirectory();
      final toolInfo = File('${directory.path}/esptool.exe');

      // Agar fayl hali ko'chmagan bo'lsa, assetsdan olib o'tamiz
      if (!await toolInfo.exists()) {
        final byteData = await rootBundle.load('assets/esptool.exe');
        await toolInfo.writeAsBytes(byteData.buffer.asUint8List());
      }

      String binPath = _pathController.text.replaceAll('"', '').trim();
      String port = _selectedPort!;

      _addLog("Port: $port");
      _addLog("Fayl: $binPath");
      _addLog("FLASHING KETDI! (Kuting...)");

      // AGENT VAZIFASI: esptoolni ishga tushirish
      final process = await Process.start(
        toolInfo.path,
        [
          '-p', port,
          '-b', '460800',  // Tezlik
          'write_flash',
          '0x00000',       // Start address
          binPath
        ],
        runInShell: true,
      );

      // Natijani jonli o'qish
      process.stdout.transform(utf8.decoder).listen((data) {
        _addLog(data.trim());
      });

      process.stderr.transform(utf8.decoder).listen((data) {
        // esptool ba'zan loglarni stderr ga yozadi, bu normal holat
        _addLog(data.trim());
      });

      int exitCode = await process.exitCode;
      if (exitCode == 0) {
        _addLog("\n✅ MUVAFFAQIYATLI YOZILDI!");
      } else {
        _addLog("\n❌ XATOLIK BO'LDI. Loglarni tekshiring.");
      }

    } catch (e) {
      _addLog("Dastur xatosi: $e");
    } finally {
      setState(() => _isFlashing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Simple ESP32 Flasher"), backgroundColor: Colors.blueAccent),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          children: [
            // PORT TANLASH
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _selectedPort,
                    hint: const Text("Portni tanlang"),
                    items: _ports.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                    onChanged: (v) => setState(() => _selectedPort = v),
                    decoration: const InputDecoration(border: OutlineInputBorder(), labelText: "COM Port"),
                  ),
                ),
                IconButton(onPressed: _getWindowsPorts, icon: const Icon(Icons.refresh, color: Colors.blue)),
              ],
            ),
            const SizedBox(height: 15),

            // FAYL TANLASH
            TextField(
              controller: _pathController,
              decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: "Bin fayl yo'li",
                  prefixIcon: Icon(Icons.file_present),
                  hintText: "C:\\Users\\...\\firmware.bin"
              ),
            ),
            const SizedBox(height: 20),

            // START TUGMASI
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _isFlashing ? null : _startFlashing,
                style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                child: Text(_isFlashing ? "YOZILMOQDA..." : "START (FLASH)", style: const TextStyle(fontSize: 18)),
              ),
            ),
            const SizedBox(height: 20),

            // LOG EKRANI
            Expanded(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(5)),
                child: SingleChildScrollView(
                  controller: _scrollController,
                  child: Text(_logs, style: const TextStyle(color: Colors.greenAccent, fontFamily: 'Consolas')),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}