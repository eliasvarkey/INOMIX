// lib/main.dart
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mime/mime.dart';

enum ChatRole { user, model }

/* ─────────────────────────────────────────────────────────────
 * CONFIG
 * ───────────────────────────────────────────────────────────── */

const String kApiBase = "http://127.0.0.1:8000";

// Your two keys, plus optional --dart-define=GEMINI_API_KEY at run time
const String kGeminiKey1 = "AIzaSyBhIW-R6s-Y7EDTYYTbCsUhdf1-MPCWf_w";
const String kGeminiKey2 = "AIzaSyATF10LtaM1ku8_8aDRit59OiBsbRNeWFQ";

// We’ll test these models in this order
const List<String> kCandidateModels = [
  "gemini-1.5-flash",
  "gemini-1.5-pro",
  "gemini-1.0-pro",
];

/* ───────────────────────────────────────────────────────────── */

void main() => runApp(const InomixApp());

class InomixApp extends StatelessWidget {
  const InomixApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'INOMIX',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color.fromARGB(255, 210, 110, 80),
      ),
      home: const RootShell(),
    );
  }
}

/* ─────────────────────────────────────────────────────────────
 * ROOT SHELL
 * ───────────────────────────────────────────────────────────── */

class RootShell extends StatefulWidget {
  const RootShell({super.key});
  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  int _index = 0; // 0 Feed, 1 Overview AI, 2 Analysis AI
  late final List<Widget> _pages;

  String _pickKey() {
    final fromDefine = const String.fromEnvironment('GEMINI_API_KEY').trim();
    if (fromDefine.isNotEmpty) return fromDefine;
    if (kGeminiKey1.isNotEmpty) return kGeminiKey1;
    return kGeminiKey2;
  }

  @override
  void initState() {
    super.initState();
    final apiKey = _pickKey();
    _pages = [
      const CountriesFeedPage(),
      GeminiChatPage(title: "Overview AI", apiKey: apiKey),
      GeminiChatPage(title: "Analysis AI", apiKey: apiKey),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          switchInCurve: Curves.easeOutBack,
          child: Text(
            _index == 0 ? "INOMIX" : (_index == 1 ? "Overview AI" : "Analysis AI"),
            key: ValueKey(_index),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ),
      body: IndexedStack(index: _index, children: _pages),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Container(
            height: 64,
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: cs.outlineVariant, width: 2),
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(.05), blurRadius: 10)],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly, // center 3 icons
              children: [
                _NavIcon(
                  icon: Icons.auto_awesome, // Overview AI
                  selected: _index == 1,
                  onTap: () => setState(() => _index = 1),
                ),
                _NavIcon(
                  icon: Icons.inventory_2, // Feed
                  selected: _index == 0,
                  onTap: () => setState(() => _index = 0),
                ),
                _NavIcon(
                  icon: Icons.bolt, // Analysis AI
                  selected: _index == 2,
                  onTap: () => setState(() => _index = 2),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavIcon extends StatelessWidget {
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  const _NavIcon({required this.icon, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkResponse(
      onTap: onTap,
      radius: 36,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: selected ? cs.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(icon, size: 28, color: selected ? cs.onPrimaryContainer : cs.onSurface),
      ),
    );
  }
}

/* ─────────────────────────────────────────────────────────────
 * FEED DATA + API
 * ───────────────────────────────────────────────────────────── */

class Country {
  final String iso3;
  final String name;
  Country(this.iso3, this.name);
}

class SeriesPoint {
  final int year;
  final double value;
  SeriesPoint(this.year, this.value);
}

class SeriesPayload {
  final String unit;
  final List<SeriesPoint> series;
  final int latestYear;
  SeriesPayload({required this.unit, required this.series, required this.latestYear});
}

class Api {
  final http.Client _c = http.Client();

  Future<List<Country>> countries() async {
    final r = await _c.get(Uri.parse("$kApiBase/countries"));
    if (r.statusCode != 200) {
      throw Exception("Failed to reach $kApiBase/countries (status ${r.statusCode}). ${r.body}");
    }
    final m = jsonDecode(r.body) as Map<String, dynamic>;
    final List list = m["countries"] as List;
    return list.map((e) => Country(e["iso3"], e["name"])).toList();
  }

  Future<SeriesPayload> series({
    required String metric,
    required String iso3,
    int? start,
    int? end,
  }) async {
    final qp = {
      "iso3": iso3,
      if (start != null) "start": "$start",
      if (end != null) "end": "$end",
    };
    final uri = Uri.parse("$kApiBase/series/$metric").replace(queryParameters: qp);
    final r = await _c.get(uri);
    if (r.statusCode != 200) {
      throw Exception("Series error: ${r.statusCode} ${r.body}");
    }
    final m = jsonDecode(r.body) as Map<String, dynamic>;
    final unit = (m["unit"] as String?) ?? "";
    final List s = m["series"] as List;
    final pts = s.map((e) => SeriesPoint(e["date"] as int, (e["value"] as num).toDouble())).toList();
    final latestYear = pts.isEmpty ? 0 : pts.last.year;
    return SeriesPayload(unit: unit, series: pts, latestYear: latestYear);
  }
}

/* ─────────────────────────────────────────────────────────────
 * FEED UI
 * ───────────────────────────────────────────────────────────── */

class CountriesFeedPage extends StatefulWidget {
  const CountriesFeedPage({super.key});
  @override
  State<CountriesFeedPage> createState() => _CountriesFeedPageState();
}

class _CountriesFeedPageState extends State<CountriesFeedPage> {
  final _api = Api();
  final TextEditingController _search = TextEditingController();

  List<Country> _all = [];
  String _metric = "cdv";
  bool _loading = true;
  String? _error;
  final Map<String, SeriesPayload> _cache = {};

  @override
  void initState() {
    super.initState();
    _loadCountries();
    _search.addListener(() => setState(() {}));
  }

  Future<void> _loadCountries() async {
    try {
      final list = await _api.countries();
      setState(() {
        _all = list;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  List<Country> get _filtered {
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return _all;
    return _all.where((c) => c.iso3.toLowerCase().contains(q) || c.name.toLowerCase().contains(q)).toList();
  }

  Future<SeriesPayload> _getSeries(String iso3) async {
    final key = "$iso3|$_metric";
    if (_cache.containsKey(key)) return _cache[key]!;
    final data = await _api.series(metric: _metric, iso3: iso3, start: 2000);
    _cache[key] = data;
    return data;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: _MetricSegmented(
            value: _metric,
            onChanged: (m) => setState(() {
              _metric = m;
              _cache.clear();
            }),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: _SearchPill(controller: _search),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : (_error != null
                  ? Center(child: Text(_error!, style: const TextStyle(color: Colors.red)))
                  : RefreshIndicator(
                      onRefresh: () async {
                        _cache.clear();
                        await _loadCountries();
                      },
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        itemCount: _filtered.length,
                        itemBuilder: (context, i) {
                          final c = _filtered[i];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: _CountryCard(
                              country: c,
                              fetcher: () => _getSeries(c.iso3),
                            ),
                          );
                        },
                      ),
                    )),
        ),
      ],
    );
  }
}

class _MetricSegmented extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const _MetricSegmented({required this.value, required this.onChanged});

  static const items = [
    ("cdv", "CDV"),
    ("cdv_salary", "CDVₛ"),
    ("iwa_net", "IWAₙ"),
    ("iwa_inflow", "IWA↗"),
    ("current_account", "CA"),
  ];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: cs.outline, width: 2),
      ),
      child: Row(
        children: items.map((e) {
          final (key, label) = e;
          final selected = value == key;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => onChanged(key),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: selected ? Theme.of(context).colorScheme.primary : cs.secondaryContainer.withOpacity(.4),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: selected
                        ? [BoxShadow(color: cs.primary.withOpacity(.35), blurRadius: 12, offset: const Offset(0, 4))]
                        : null,
                  ),
                  child: Center(
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOut,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: selected ? cs.onPrimary : cs.onSurface,
                      ),
                      child: Text(label),
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _SearchPill extends StatelessWidget {
  final TextEditingController controller;
  const _SearchPill({required this.controller});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: cs.secondaryContainer.withOpacity(.35),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: cs.outline, width: 2),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          const Icon(Icons.search, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              decoration: const InputDecoration(
                hintText: "Search country (USA, Japan, …)",
                border: InputBorder.none,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CountryCard extends StatelessWidget {
  final Country country;
  final Future<SeriesPayload> Function() fetcher;
  const _CountryCard({required this.country, required this.fetcher});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: cs.outlineVariant, width: 2),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8)],
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("${country.name}:", style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          FutureBuilder<SeriesPayload>(
            future: fetcher(),
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const SizedBox(height: 160, child: Center(child: CircularProgressIndicator()));
              }
              if (snap.hasError) {
                return SizedBox(
                  height: 160,
                  child: Center(child: Text("${snap.error}", style: const TextStyle(color: Colors.red))),
                );
              }
              final payload = snap.data!;
              if (payload.series.isEmpty) {
                return const SizedBox(height: 160, child: Center(child: Text("No data")));
              }
              return _MiniChart(payload: payload);
            },
          ),
        ],
      ),
    );
  }
}

class _MiniChart extends StatelessWidget {
  final SeriesPayload payload;
  const _MiniChart({required this.payload});
  @override
  Widget build(BuildContext context) {
    final points = payload.series;
    final minX = points.first.year.toDouble();
    final maxX = points.last.year.toDouble();

    String formatY(double v) {
      if (payload.unit == "index") {
        return "${v.toStringAsFixed(2)} index";
      } else if (payload.unit == '\$') {
        final s = NumberFormat.compact().format(v);
        return "$s \$";
      }
      return NumberFormat.compact().format(v) + (payload.unit.isEmpty ? "" : " ${payload.unit}");
    }

    return SizedBox(
      height: 180,
      child: LineChart(
        LineChartData(
          minX: minX,
          maxX: maxX,
          gridData: const FlGridData(show: true),
          titlesData: FlTitlesData(
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 72,
                getTitlesWidget: (v, _) => Text(formatY(v)),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 24,
                interval: ((maxX - minX) / 4).clamp(1, 10),
                getTitlesWidget: (v, _) => Text(v.toInt().toString()),
              ),
            ),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          ),
          lineBarsData: [
            LineChartBarData(
              isCurved: true,
              barWidth: 2,
              dotData: const FlDotData(show: false),
              spots: points.map((p) => FlSpot(p.year.toDouble(), p.value)).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

/* ─────────────────────────────────────────────────────────────
 * LIGHTWEIGHT GEMINI REST CLIENT (v1↔v1beta auto)
 * ───────────────────────────────────────────────────────────── */

class GeminiRestClient {
  final String apiKey;
  String? _baseUrl; // https://generativelanguage.googleapis.com/v1 or /v1beta
  String? _model;   // chosen working model

  GeminiRestClient(this.apiKey);

  Future<void> ensureReady() async {
    if (_baseUrl != null && _model != null) return;

    final bases = [
      "https://generativelanguage.googleapis.com/v1",
      "https://generativelanguage.googleapis.com/v1beta",
    ];

    for (final base in bases) {
      for (final m in kCandidateModels) {
        final ok = await _test(base, m);
        if (ok) {
          _baseUrl = base;
          _model = m;
          return;
        }
      }
    }
    throw Exception(
        "No Gemini model available for this API key (tried v1 and v1beta). "
        "Enable gemini-1.5-flash or gemini-1.5-pro for this key.");
  }

  Future<bool> _test(String base, String model) async {
    try {
      final uri = Uri.parse("$base/models/$model:generateContent?key=$apiKey");
      final body = {
        "contents": [
          {"parts": [{"text": "ping"}]}
        ],
      };
      final r = await http.post(uri,
          headers: {"Content-Type": "application/json"},
          body: jsonEncode(body));
      if (r.statusCode == 200) return true;
      // 404/permission -> not OK for this base/model
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<String> send({
    required String text,
    List<_Attachment> images = const [],
  }) async {
    await ensureReady();
    final base = _baseUrl!;
    final model = _model!;
    final uri = Uri.parse("$base/models/$model:generateContent?key=$apiKey");

    final parts = <Map<String, dynamic>>[];
    if (text.isNotEmpty) parts.add({"text": text});
    for (final img in images) {
      parts.add({
        "inlineData": {
          "mimeType": img.mime,
          "data": base64Encode(img.bytes),
        }
      });
    }

    final payload = {
      "contents": [
        {"parts": parts}
      ],
    };

    final r = await http.post(uri,
        headers: {"Content-Type": "application/json"},
        body: jsonEncode(payload));

    if (r.statusCode != 200) {
      throw Exception("Gemini error ${r.statusCode}: ${r.body}");
    }

    final m = jsonDecode(r.body) as Map<String, dynamic>;
    final candidates = m["candidates"] as List<dynamic>?;
    if (candidates == null || candidates.isEmpty) return "(no response)";
    final content = candidates.first["content"] as Map<String, dynamic>?;
    final partsOut = (content?["parts"] as List<dynamic>? ?? []);
    final buf = StringBuffer();
    for (final p in partsOut) {
      final t = p["text"];
      if (t is String) buf.write(t);
    }
    return buf.isEmpty ? "(no response)" : buf.toString();
  }
}

/* ─────────────────────────────────────────────────────────────
 * GEMINI CHAT UI (uses REST client above)
 * ───────────────────────────────────────────────────────────── */

class GeminiChatPage extends StatefulWidget {
  final String title;
  final String apiKey;
  const GeminiChatPage({super.key, required this.title, required this.apiKey});

  @override
  State<GeminiChatPage> createState() => _GeminiChatPageState();
}

class _GeminiChatPageState extends State<GeminiChatPage> {
  final _input = TextEditingController();
  final List<_Msg> _msgs = [];
  final List<_Attachment> _attachments = [];
  GeminiRestClient? _client;
  bool _booting = false;

  bool get _hasKey => widget.apiKey.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (_hasKey) {
      _client = GeminiRestClient(widget.apiKey);
      _prime();
    }
  }

  Future<void> _prime() async {
    setState(() => _booting = true);
    try {
      await _client!.ensureReady();
    } catch (e) {
      setState(() => _msgs.add(_Msg(role: ChatRole.model, text: "Error: $e")));
    } finally {
      if (mounted) setState(() => _booting = false);
    }
  }

  Future<void> _pickImage(ImageSource src) async {
    final picker = ImagePicker();
    final x = await picker.pickImage(source: src, imageQuality: 95);
    if (x == null) return;
    final bytes = await x.readAsBytes();
    final mime = lookupMimeType(x.name) ?? 'image/jpeg';
    setState(() {
      _attachments.add(_Attachment(filename: x.name, bytes: bytes, mime: mime));
    });
  }

  Future<void> _send() async {
    if (!_hasKey || _client == null) return;
    final text = _input.text.trim();
    if (text.isEmpty && _attachments.isEmpty) return;

    final imgsCopy = List<_Attachment>.from(_attachments);
    setState(() {
      _msgs.add(_Msg(role: ChatRole.user, text: text, images: imgsCopy));
      _input.clear();
      _attachments.clear();
    });

    try {
      final out = await _client!.send(text: text, images: imgsCopy);
      setState(() => _msgs.add(_Msg(role: ChatRole.model, text: out)));
    } catch (e) {
      setState(() => _msgs.add(_Msg(role: ChatRole.model, text: "Error: $e")));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final disabled = !_hasKey || _booting;
    return Column(
      children: [
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            itemCount: _msgs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final m = _msgs[i];
              final isUser = m.role == ChatRole.user;
              return Align(
                alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.all(14),
                  constraints: const BoxConstraints(maxWidth: 560),
                  decoration: BoxDecoration(
                    color: isUser ? cs.primaryContainer : cs.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: cs.outlineVariant),
                    boxShadow: [BoxShadow(color: Colors.black.withOpacity(.05), blurRadius: 8)],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (m.text.isNotEmpty) Text(m.text),
                      if (m.images.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: m.images
                              .map((img) => ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.memory(img.bytes, width: 140, height: 100, fit: BoxFit.cover),
                                  ))
                              .toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        if (_attachments.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: SizedBox(
              height: 80,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _attachments.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final a = _attachments[i];
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.memory(a.bytes, width: 120, height: 80, fit: BoxFit.cover),
                      ),
                      Positioned(
                        right: -8,
                        top: -8,
                        child: IconButton(
                          onPressed: () => setState(() => _attachments.removeAt(i)),
                          icon: const Icon(Icons.close, size: 18),
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.black54, foregroundColor: Colors.white,
                            padding: EdgeInsets.zero, minimumSize: const Size(28, 28),
                          ),
                        ),
                      )
                    ],
                  );
                },
              ),
            ),
          ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Row(
              children: [
                IconButton(
                  onPressed: disabled ? null : () => _pickImage(ImageSource.gallery),
                  icon: const Icon(Icons.photo),
                  tooltip: 'Gallery',
                ),
                IconButton(
                  onPressed: disabled ? null : () => _pickImage(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera),
                  tooltip: 'Camera',
                ),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: cs.secondaryContainer.withOpacity(.35),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: cs.outline, width: 2),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      controller: _input,
                      enabled: !disabled,
                      decoration: InputDecoration(
                        hintText: !_hasKey
                            ? "Add GEMINI_API_KEY via --dart-define"
                            : (_booting ? "Connecting to Gemini…" : "Ask or describe an image…"),
                        border: InputBorder.none,
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  onPressed: disabled ? null : _send,
                  icon: const Icon(Icons.send),
                  label: const Text("Send"),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/* ─────────────────────────────────────────────────────────────
 * Shared message structs
 * ───────────────────────────────────────────────────────────── */

class _Attachment {
  final String filename;
  final Uint8List bytes;
  final String mime;
  _Attachment({required this.filename, required this.bytes, required this.mime});
}

class _Msg {
  final ChatRole role;
  final String text;
  final List<_Attachment> images;
  _Msg({required this.role, required this.text, this.images = const []});
}