import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../api_config.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _messages = <({bool isQuestion, String text, List<Widget> sources})>[];
  bool _loading = false;
  bool _pickingAudio = false;
  static const _audioExtensions = [
    'mp3',
    'mp4',
    'm4a',
    'wav',
    'webm',
    'mpeg',
    'mpga',
    'ogg',
    'flac',
  ];

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _showLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  Future<void> _pickAudio() async {
    if (_loading || _pickingAudio) return;
    setState(() => _pickingAudio = true);
    try {
      final audio = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(label: 'Audio', extensions: _audioExtensions),
        ],
      );
      if (audio != null && mounted) await _send(audio: audio);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Impossible d’ouvrir le fichier audio.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _pickingAudio = false);
    }
  }

  Future<void> _send({XFile? audio}) async {
    final question = _input.text.trim();
    if (_loading || (audio == null && question.isEmpty)) return;
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Reconnecte-toi pour poser une question.'),
        ),
      );
      return;
    }

    final questions = _messages.where((message) => message.isQuestion).toList();
    final previousQuestions = questions.reversed
        .take(3)
        .map((message) => message.text)
        .toList()
        .reversed
        .toList();
    final messageIndex = _messages.length;
    if (audio == null) _input.clear();
    final messageText = audio == null ? question : 'Audio · ${audio.name}';
    setState(() {
      _loading = true;
      _messages.add((isQuestion: true, text: messageText, sources: []));
    });
    _showLatest();
    try {
      final authorization = {'Authorization': 'Bearer ${session.accessToken}'};
      final http.Response response;
      if (audio == null) {
        response = await http
            .post(
              Uri.parse('$apiUrl/api/chat'),
              headers: {...authorization, 'Content-Type': 'application/json'},
              body: jsonEncode({
                'question': question,
                'previous_questions': previousQuestions,
              }),
            )
            .timeout(const Duration(seconds: 40));
      } else {
        if (await audio.length() > 10 * 1024 * 1024) {
          throw const FormatException('Le fichier audio dépasse 10 Mo.');
        }
        final extension = audio.name.split('.').last.toLowerCase();
        if (!_audioExtensions.contains(extension)) {
          throw const FormatException(
            'Ce format audio n’est pas pris en charge.',
          );
        }
        response = await http
            .post(
              Uri.parse('$apiUrl/api/chat/audio')
                  .replace(queryParameters: {'format': extension}),
              headers: {
                ...authorization,
                'Content-Type': 'application/octet-stream',
              },
              body: await audio.readAsBytes(),
            )
            .timeout(const Duration(seconds: 85));
      }
      if (!mounted) return;
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode == 401) {
        throw const FormatException('Reconnecte-toi pour continuer.');
      }
      if (response.statusCode != 200) {
        final detail = data['detail'];
        if (detail is String) throw FormatException(detail);
        throw StateError('Chat indisponible');
      }
      final passages = data['sources'] as List;
      final portraits = (data['portraits'] as List?) ?? [];
      final portraitCards = portraits.map<Widget>((portrait) {
        final name = portrait['name'] as String;
        final page = portrait['page'] as int;
        final slug = portrait['slug'] as String;
        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Image.network(
                '$apiUrl/api/brochure/portraits/$slug',
                width: 180,
                height: 180,
                fit: BoxFit.contain,
                semanticLabel: 'Portrait de $name',
                errorBuilder: (_, _, _) => const Text('Portrait indisponible'),
              ),
              Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
              TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => Dialog(
                    child: InteractiveViewer(
                      maxScale: 5,
                      child: Image.network('$apiUrl/api/brochure/pages/$page'),
                    ),
                  ),
                ),
                child: Text('Brochure EMSI · page $page'),
              ),
            ],
          ),
        );
      });
      final passageCards = List<Widget>.generate(passages.length, (index) {
        final source = passages[index];
        final page = source['page'] as int;
        final imageUrl = '$apiUrl/api/brochure/pages/$page';
        return ExpansionTile(
          initiallyExpanded: index == 0 && data['generated'] == false,
          title: Text('Brochure EMSI · page $page'),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          children: [
            SelectableText(source['text'] as String),
            const SizedBox(height: 12),
            Image.network(
              imageUrl,
              height: 250,
              fit: BoxFit.contain,
              semanticLabel: 'Image de la page $page de la brochure',
              errorBuilder: (_, _, _) => const Text('Aperçu indisponible'),
            ),
            TextButton.icon(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (context) => Dialog(
                  child: InteractiveViewer(
                    maxScale: 5,
                    child: Image.network(imageUrl, fit: BoxFit.contain),
                  ),
                ),
              ),
              icon: const Icon(Icons.zoom_in),
              label: const Text('Agrandir la page'),
            ),
          ],
        );
      });
      setState(() {
        final transcript = data['transcript'];
        if (transcript is String) {
          final questionText = String.fromCharCodes(transcript.runes.take(500));
          _messages[messageIndex] = (
            isQuestion: true,
            text: questionText,
            sources: [],
          );
        }
        _messages.add((
          isQuestion: false,
          text: data['answer'] as String,
          sources: [...portraitCards, ...passageCards],
        ));
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _messages.add((
          isQuestion: false,
          text: error is FormatException
              ? error.message
              : 'Le chatbot est indisponible. Réessaie dans un instant.',
          sources: [],
        ));
      });
      if (audio == null && _input.text.isEmpty) _input.text = question;
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        _showLatest();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('EMSI Chatbot')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              children: [
                Expanded(
                  child: _messages.isEmpty
                      ? const Center(
                          child: Text(
                            'Pose une question sur la brochure EMSI.',
                          ),
                        )
                      : ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.all(16),
                          itemCount: _messages.length,
                          itemBuilder: (context, index) {
                            final message = _messages[index];
                            return Align(
                              alignment: message.isQuestion
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              child: Card(
                                color: message.isQuestion
                                    ? colors.primaryContainer
                                    : colors.surfaceContainer,
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SelectableText(message.text),
                                      ...message.sources,
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
                if (_loading) const LinearProgressIndicator(),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _input,
                          maxLength: 500,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          decoration: const InputDecoration(
                            labelText: 'Ta question',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Joindre un fichier audio',
                        onPressed: _loading || _pickingAudio
                            ? null
                            : _pickAudio,
                        icon: const Icon(Icons.audio_file_outlined),
                      ),
                      IconButton.filled(
                        tooltip: 'Envoyer',
                        onPressed: _loading ? null : _send,
                        icon: const Icon(Icons.send),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
