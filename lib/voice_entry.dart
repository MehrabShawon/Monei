
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'models.dart';
import 'pages_transactions.dart';
import 'state.dart';
import 'voice_parse.dart';
import 'widgets.dart';

/// API voice entry (v1.0.17): records audio natively, sends it to a
/// user-configured AI API (Gemini or any OpenAI-compatible endpoint),
/// and opens the confirm screen. Old on-device speech recognition is
/// gone entirely. Never auto-saves.
const bool voiceEnabled = true;
const _recChannel = MethodChannel('com.shawon.xpense/voice');

class VoiceApiConfig {
  final String provider; // 'gemini' | 'openai'
  final String apiKey;
  final String baseUrl;
  final String model;
  const VoiceApiConfig(this.provider, this.apiKey, this.baseUrl, this.model);
  bool get ready => apiKey.trim().isNotEmpty;
}

VoiceApiConfig voiceApiConfig(AppState s) {
  final p = s.prefs;
  final provider = p?.getString('voice_api_provider') ?? 'gemini';
  return VoiceApiConfig(
    provider,
    p?.getString('voice_api_key') ?? '',
    p?.getString('voice_api_base') ??
        (provider == 'gemini'
            ? 'https://generativelanguage.googleapis.com/v1beta'
            : 'https://api.openai.com/v1'),
    p?.getString('voice_api_model') ??
        (provider == 'gemini' ? 'gemini-2.5-flash' : 'gpt-4o-mini'),
  );
}

String _prompt(AppState s) {
  final now = DateTime.now().toUtc().add(const Duration(hours: 6));
  final iso = now.toIso8601String().substring(0, 16);
  return 'You convert a spoken expense/income note (Bangla, English, or mixed) '
    'into JSON. Current date/time in Asia/Dhaka: $iso. '
    'The speaker may mention MULTIPLE separate transactions in one note; '
    'return one entry per transaction, never merge them. '
    'Reply with ONLY this JSON object, no markdown: '
    '{"transcript":"what was said, in English","entries":[{'
    '"description":"short title in English","amount":number or null,'
    '"type":"expense" or "income",'
    '"category":"exact name from list or null",'
    '"account":"exact name from list or null",'
    '"datetime":"ISO 8601 local datetime or null"}]}. '
    'Resolve spoken dates/times against the current date/time: '
    'ajke/today, gotokal/yesterday, agamikal/tomorrow, shokale=morning, '
    'dupure=midday, bikale=afternoon/evening, rate=night, '
    '"shokale 10 tay"=today 10:00, "gotokal rate"=yesterday night. '
    'If no date/time is spoken, datetime is null. '
    'Expense categories: ${s.categories.where((c) => c.type == 'expense').map((c) => c.name).join(', ')}. '
    'Income categories: ${s.categories.where((c) => c.type == 'income').map((c) => c.name).join(', ')}. '
    'Accounts: ${s.accounts.map((a) => a.name).join(', ')}. '
    'Amounts may be spoken in Bangla words (ponchash=50, eksho=100, hajar=1000, lakh=100000). '
    'Default type expense. Description is just the item, e.g. Rickshaw, Biryani, Tea. '
    'Money received from someone (e.g. mother sent 1000) is income.';
}

VoiceParse _toParse(Map<String, dynamic> j, AppState s, [String? transcriptIn]) {
  final transcript = transcriptIn ?? (j['transcript'] ?? '').toString();
  // Fallback parser fills anything the model missed.
  final fb = parseVoice(transcript,
      categories: [for (final c in s.categories) VoiceCategory(c.name, c.type)],
      accounts: [for (final a in s.accounts) a.name]);
  final amt = j['amount'];
  return VoiceParse(
    raw: transcript.isEmpty ? 'Voice entry' : transcript,
    amount: amt is num ? amt.toDouble() : fb.amount,
    type: j['type'] == 'income' ? 'income' : (j['type'] == 'expense' ? 'expense' : fb.type),
    categoryName: (j['category'] as String?) ?? fb.categoryName,
    accountName: (j['account'] as String?) ?? fb.accountName,
    description: ((j['description'] as String?)?.trim().isNotEmpty ?? false)
        ? (j['description'] as String).trim() : fb.description,
    dateTime: DateTime.tryParse((j['datetime'] ?? '').toString()) ??
        parseRelativeDateTime(transcript),
  );
}

List<VoiceParse> voiceParsesFromJson(Map<String, dynamic> j, AppState s) {
  final transcript = (j['transcript'] ?? '').toString();
  final entries = j['entries'];
  if (entries is List && entries.isNotEmpty) {
    return [for (final e in entries)
      if (e is Map) _toParse(Map<String, dynamic>.from(e), s, transcript)];
  }
  return [_toParse(j, s, transcript)];
}

Map<String, dynamic> _extractJson(String text) {
  final start = text.indexOf('{');
  final end = text.lastIndexOf('}');
  if (start < 0 || end <= start) throw 'AI reply was not JSON: $text';
  return jsonDecode(text.substring(start, end + 1)) as Map<String, dynamic>;
}

Future<String> _postJson(Uri uri, Map<String, String> headers, Object body) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final req = await client.postUrl(uri);
    headers.forEach(req.headers.set);
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode(body));
    final resp = await req.close().timeout(const Duration(seconds: 60));
    final text = await resp.transform(utf8.decoder).join();
    if (resp.statusCode >= 300) {
      throw 'API error ${resp.statusCode}: ${text.length > 300 ? text.substring(0, 300) : text}';
    }
    return text;
  } finally {
    client.close();
  }
}

Future<List<VoiceParse>> transcribeWithApi(AppState s, File audio) async {
  final cfg = voiceApiConfig(s);
  if (!cfg.ready) throw 'No API key set. Add one in Settings > Voice API.';
  final bytes = await audio.readAsBytes();
  if (cfg.provider == 'gemini') {
    final base = cfg.baseUrl.replaceAll(RegExp(r'/$'), '');
    final text = await _postJson(
      Uri.parse('$base/models/${cfg.model}:generateContent'),
      {'x-goog-api-key': cfg.apiKey},
      {'contents': [{'parts': [
        {'text': _prompt(s)},
        {'inline_data': {'mime_type': 'audio/mp4', 'data': base64Encode(bytes)}},
      ]}], 'generationConfig': {'responseMimeType': 'application/json'}},
    );
    final j = jsonDecode(text) as Map<String, dynamic>;
    final parts = (((j['candidates'] as List).first as Map)['content'] as Map)['parts'] as List;
    return voiceParsesFromJson(_extractJson((parts.first as Map)['text'].toString()), s);
  }
  // OpenAI-compatible: Whisper transcription, then chat parse.
  final base = cfg.baseUrl.replaceAll(RegExp(r'/$'), '');
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  String transcript;
  try {
    final boundary = 'xpense${DateTime.now().microsecondsSinceEpoch}';
    final req = await client.postUrl(Uri.parse('$base/audio/transcriptions'));
    req.headers.set('Authorization', 'Bearer ${cfg.apiKey}');
    req.headers.contentType =
        ContentType('multipart', 'form-data', parameters: {'boundary': boundary});
    final head = '--$boundary\r\nContent-Disposition: form-data; name="model"\r\n\r\nwhisper-1\r\n'
        '--$boundary\r\nContent-Disposition: form-data; name="file"; filename="voice.m4a"\r\n'
        'Content-Type: audio/mp4\r\n\r\n';
    req.write(head);
    req.add(bytes);
    req.write('\r\n--$boundary--\r\n');
    final resp = await req.close().timeout(const Duration(seconds: 60));
    final text = await resp.transform(utf8.decoder).join();
    if (resp.statusCode >= 300) throw 'Transcription error ${resp.statusCode}: $text';
    transcript = (jsonDecode(text) as Map)['text'].toString();
  } finally {
    client.close();
  }
  final text = await _postJson(
    Uri.parse('$base/chat/completions'),
    {'Authorization': 'Bearer ${cfg.apiKey}'},
    {'model': cfg.model, 'messages': [
      {'role': 'system', 'content': _prompt(s)},
      {'role': 'user', 'content': transcript},
    ], 'response_format': {'type': 'json_object'}},
  );
  final j = jsonDecode(text) as Map<String, dynamic>;
  final content = (((j['choices'] as List).first as Map)['message'] as Map)['content'].toString();
  final parsed = _extractJson(content);
  parsed['transcript'] ??= transcript;
  return voiceParsesFromJson(parsed, s);
}

Future<String> testVoiceApi(AppState s) async {
  final cfg = voiceApiConfig(s);
  if (!cfg.ready) throw 'Enter an API key first.';
  final base = cfg.baseUrl.replaceAll(RegExp(r'/$'), '');
  if (cfg.provider == 'gemini') {
    await _postJson(Uri.parse('$base/models/${cfg.model}:generateContent'),
        {'x-goog-api-key': cfg.apiKey},
        {'contents': [{'parts': [{'text': 'Reply with OK'}]}]});
  } else {
    await _postJson(Uri.parse('$base/chat/completions'),
        {'Authorization': 'Bearer ${cfg.apiKey}'},
        {'model': cfg.model, 'messages': [{'role': 'user', 'content': 'Reply with OK'}], 'max_tokens': 5});
  }
  return 'Connection OK (${cfg.model})';
}

Future<void> startVoiceEntry(BuildContext context, AppState state) async {
  if (!voiceApiConfig(state).ready) {
    final go = await showDialog<bool>(context: context, builder: (_) => AlertDialog(
      title: const Text('Voice API not set up'),
      content: const Text('Add your Gemini or OpenAI-compatible API key in '
          'Settings > Voice API, then speak Bangla or English and the AI '
          'fills the expense for you.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Later')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Set up')),
      ]));
    if (go == true && context.mounted) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => VoiceApiPage(state)));
    }
    return;
  }
  final parses = await showModalBottomSheet<List<VoiceParse>>(
    context: context, isScrollControlled: true,
    builder: (_) => _RecordSheet(state));
  if (parses != null && parses.isNotEmpty && context.mounted) {
    Navigator.push(context, MaterialPageRoute(
        builder: (_) => parses.length == 1
            ? AddTransactionPage(state, voice: parses.first)
            : VoiceMultiConfirmPage(state, parses)));
  }
}

class _RecordSheet extends StatefulWidget {
  final AppState state;
  const _RecordSheet(this.state);
  @override State<_RecordSheet> createState() => _RecordSheetState();
}

class _RecordSheetState extends State<_RecordSheet> {
  bool recording = false, busy = false;
  String? error;
  int seconds = 0;
  Timer? timer;
  String? path;

  Future<void> _toggle() async {
    if (busy) return;
    if (!recording) {
      try {
        final dir = await getTemporaryDirectory();
        path = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
        await _recChannel.invokeMethod('start', {'path': path});
        setState(() { recording = true; error = null; seconds = 0; });
        timer = Timer.periodic(const Duration(seconds: 1),
            (_) => setState(() => seconds++));
      } on PlatformException catch (e) {
        setState(() => error = e.message ?? 'Microphone unavailable');
      }
    } else {
      timer?.cancel();
      setState(() { recording = false; busy = true; });
      try {
        await _recChannel.invokeMethod('stop');
        final parses = await transcribeWithApi(widget.state, File(path!));
        if (mounted) Navigator.pop(context, parses);
      } catch (e) {
        if (mounted) setState(() { busy = false; error = '$e'; });
      }
    }
  }

  @override void dispose() {
    timer?.cancel();
    if (recording) _recChannel.invokeMethod('stop').catchError((_) => null);
    super.dispose();
  }

  @override Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + MediaQuery.of(context).padding.bottom),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(busy ? 'Asking AI…' : recording ? 'Listening… $seconds s' : 'Tap mic and speak',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      Text('Bangla or English, one or many: "rickshaw 50, biryani 30, cha 20 taka". '
          'You check everything before saving.',
          textAlign: TextAlign.center,
          style: TextStyle(color: xMuted(context), height: 1.4)),
      if (error != null) Padding(padding: const EdgeInsets.only(top: 12),
          child: Text(error!, textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFFF8A80)))),
      const SizedBox(height: 20),
      SizedBox(width: 84, height: 84, child: FloatingActionButton(
        heroTag: 'recordFab',
        onPressed: busy ? null : _toggle,
        backgroundColor: recording ? const Color(0xFFD32F2F) : XColors.deepBlue,
        foregroundColor: Colors.white,
        shape: const CircleBorder(),
        child: busy
            ? const CircularProgressIndicator(color: Colors.white)
            : Icon(recording ? Icons.stop : Icons.mic, size: 38))),
      const SizedBox(height: 8),
      Text(recording ? 'Tap to stop and send' : 'Tap to record',
          style: TextStyle(color: xMuted(context), fontSize: 13)),
    ]));
}

/// Settings > Voice API (v1.0.17).
class VoiceApiPage extends StatefulWidget {
  final AppState state;
  const VoiceApiPage(this.state, {super.key});
  @override State<VoiceApiPage> createState() => _VoiceApiPageState();
}

class _VoiceApiPageState extends State<VoiceApiPage> {
  late String provider;
  late final TextEditingController keyC, baseC, modelC;
  bool showKey = false, testing = false;
  String? status;

  @override void initState() {
    super.initState();
    final c = voiceApiConfig(widget.state);
    provider = c.provider;
    keyC = TextEditingController(text: c.apiKey);
    baseC = TextEditingController(text: c.baseUrl);
    modelC = TextEditingController(text: c.model);
  }

  Future<void> _save() async {
    final p = widget.state.prefs;
    await p?.setString('voice_api_provider', provider);
    await p?.setString('voice_api_key', keyC.text.trim());
    await p?.setString('voice_api_base', baseC.text.trim());
    await p?.setString('voice_api_model', modelC.text.trim());
    widget.state.refresh();
  }

  void _provider(String v) => setState(() {
        provider = v;
        baseC.text = v == 'gemini'
            ? 'https://generativelanguage.googleapis.com/v1beta'
            : 'https://api.openai.com/v1';
        modelC.text = v == 'gemini' ? 'gemini-2.5-flash' : 'gpt-4o-mini';
      });

  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Voice API')),
    body: ListView(padding: const EdgeInsets.fromLTRB(18, 12, 18, 24), children: [
      const Text('Speak Bangla or English; the AI fills description, amount, '
          'category and account. You always check before saving. '
          'Your key stays on this phone and is sent only to the provider below.',
          style: TextStyle(height: 1.45)),
      const SizedBox(height: 18),
      SegmentedPill(options: const [('gemini', 'Gemini'), ('openai', 'OpenAI-compatible')],
          selected: provider, onChanged: _provider),
      const SizedBox(height: 18),
      TextField(controller: keyC, obscureText: !showKey,
          decoration: InputDecoration(labelText: 'API key', border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                  icon: Icon(showKey ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => showKey = !showKey)))),
      const SizedBox(height: 14),
      TextField(controller: baseC,
          decoration: const InputDecoration(labelText: 'Base URL', border: OutlineInputBorder())),
      const SizedBox(height: 14),
      TextField(controller: modelC,
          decoration: InputDecoration(
              labelText: provider == 'gemini' ? 'Model' : 'Chat model (transcription: whisper-1)',
              border: const OutlineInputBorder())),
      if (status != null) Padding(padding: const EdgeInsets.only(top: 14),
          child: Text(status!, style: TextStyle(height: 1.4,
              color: status!.startsWith('Connection OK')
                  ? const Color(0xFF7BD88F) : const Color(0xFFFF8A80)))),
      const SizedBox(height: 20),
      FilledButton(onPressed: () async {
        await _save();
        if (mounted) setState(() => status = 'Saved.');
      }, child: const Text('Save')),
      const SizedBox(height: 10),
      OutlinedButton(onPressed: testing ? null : () async {
        setState(() { testing = true; status = null; });
        await _save();
        try {
          final r = await testVoiceApi(widget.state);
          if (mounted) setState(() => status = r);
        } catch (e) {
          if (mounted) setState(() => status = '$e');
        } finally {
          if (mounted) setState(() => testing = false);
        }
      }, child: Text(testing ? 'Testing…' : 'Test connection')),
    ]));
}

/// Multiple voice entries (v1.0.18): each editable/removable, Save all.
class VoiceMultiConfirmPage extends StatefulWidget {
  final AppState state;
  final List<VoiceParse> parses;
  const VoiceMultiConfirmPage(this.state, this.parses, {super.key});
  @override State<VoiceMultiConfirmPage> createState() => _MultiState();
}

class _Draft {
  final descC = TextEditingController();
  final amountC = TextEditingController();
  String type;
  Category? category;
  Account? account;
  DateTime date;
  _Draft(this.type, this.date);
}

class _MultiState extends State<VoiceMultiConfirmPage> {
  final List<_Draft> drafts = [];
  @override void initState() {
    super.initState();
    for (final v in widget.parses) {
      final d = _Draft(v.type, v.dateTime ?? DateTime.now());
      d.descC.text = v.description;
      if (v.amount != null) {
        d.amountC.text = v.amount == v.amount!.roundToDouble()
            ? v.amount!.toInt().toString() : v.amount.toString();
      }
      for (final c in widget.state.categories) {
        if (c.name == v.categoryName && c.type == v.type) d.category = c;
      }
      d.account = widget.state.defaultAccount ??
          (widget.state.accounts.isNotEmpty ? widget.state.accounts.first : null);
      for (final a in widget.state.accounts) {
        if (a.name == v.accountName) d.account = a;
      }
      drafts.add(d);
    }
  }

  void _saveAll() {
    for (final d in drafts) {
      final amt = double.tryParse(d.amountC.text.trim());
      if (amt == null || amt <= 0 || d.account == null || d.category == null) {
        snack(context, 'Check every entry: amount, category and account needed');
        return;
      }
    }
    for (final d in drafts) {
      final t = Transaction()
        ..description = d.descC.text.trim().isEmpty
            ? d.category!.name : d.descC.text.trim()
        ..amount = double.parse(d.amountC.text.trim())
        ..type = d.type
        ..creationDate = d.date;
      widget.state.saveTransaction(t, account: d.account, category: d.category);
    }
    Navigator.pop(context);
  }

  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Confirm ${drafts.length} entries')),
    body: ListView(padding: const EdgeInsets.fromLTRB(18, 10, 18, 24), children: [
      Text('Heard: “${widget.parses.first.raw}”\n'
          'Each entry is separate. Edit or remove any, then Save all.',
          style: TextStyle(fontSize: 13.5, height: 1.4, color: xMuted(context))),
      const SizedBox(height: 16),
      for (int i = 0; i < drafts.length; i++) ...[
        Card(child: Padding(padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: SegmentedPill(
                  options: const [('income', 'Income'), ('expense', 'Expense')],
                  selected: drafts[i].type,
                  onChanged: (v) => setState(() {
                        drafts[i].type = v; drafts[i].category = null; }))),
              IconButton(icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() => drafts.removeAt(i))),
            ]),
            const SizedBox(height: 12),
            AppTextField(controller: drafts[i].descC, label: 'Description'),
            AppTextField(controller: drafts[i].amountC, label: 'Amount',
                keyboard: const TextInputType.numberWithOptions(decimal: true)),
            SelectorField(label: 'Category', value: drafts[i].category?.name,
                hint: 'Select a category',
                onTap: () async {
                  final c = await selectCategoryModal(
                      context, widget.state, drafts[i].type);
                  if (c != null) setState(() => drafts[i].category = c);
                }),
            SelectorField(label: 'Account', value: drafts[i].account?.name,
                hint: 'Select an account',
                onTap: () async {
                  final a = await selectAccountModal(context, widget.state,
                      selectedId: drafts[i].account?.id);
                  if (a != null) setState(() => drafts[i].account = a);
                }),
            Row(children: [
              Expanded(child: SelectorField(label: 'Date',
                  value: '${drafts[i].date.day}-${drafts[i].date.month}-${drafts[i].date.year}', hint: 'Select date',
                  onTap: () async {
                    final d = await showDatePicker(context: context,
                        initialDate: drafts[i].date,
                        firstDate: DateTime(2000), lastDate: DateTime(2100));
                    if (d != null) setState(() => drafts[i].date = DateTime(
                        d.year, d.month, d.day,
                        drafts[i].date.hour, drafts[i].date.minute));
                  })),
              const SizedBox(width: 14),
              Expanded(child: SelectorField(label: 'Time',
                  value: timeLabel(drafts[i].date), hint: 'Select time',
                  onTap: () async {
                    final tm = await showTimePicker(context: context,
                        initialTime: TimeOfDay.fromDateTime(drafts[i].date));
                    if (tm != null) setState(() => drafts[i].date = DateTime(
                        drafts[i].date.year, drafts[i].date.month,
                        drafts[i].date.day, tm.hour, tm.minute));
                  })),
            ]),
          ]))),
        const SizedBox(height: 14),
      ],
      if (drafts.isEmpty)
        const Padding(padding: EdgeInsets.all(24),
            child: Text('All entries removed.', textAlign: TextAlign.center)),
      FormButton('Save all (${drafts.length})', drafts.isEmpty ? () {} : _saveAll),
    ]));
}
