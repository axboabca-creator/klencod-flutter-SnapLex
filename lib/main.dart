import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SnapLexApp());
}

// ============================================================================
// العلامة التجارية والترجمة (AR / EN / FR)
// Studio: AXE Open for | Developer: AZEDDIN AXE
// ============================================================================
class AppBrand {
  static const String appName = 'SnapLex';
  static const String developer = 'AZEDDIN AXE';
  static const String studio = 'AXE Open for';
}

class AppStrings {
  final String lang;
  const AppStrings(this.lang);

  String get vaultTitle => switch (lang) {
        'fr' => 'Coffre Visuel',
        'en' => 'Visual Vault',
        _ => 'الأرشيف البصري',
      };

  String get scanBtn => switch (lang) {
        'fr' => 'Scanner',
        'en' => 'Scan Page',
        _ => 'مسح صفحة',
      };

  String get searchHint => switch (lang) {
        'fr' => 'Rechercher dans les textes...',
        'en' => 'Search extracted text...',
        _ => 'ابحث داخل النصوص المستخرجة...',
      };

  String get reviewMode => switch (lang) {
        'fr' => 'Mode Révision',
        'en' => 'Review Mode',
        _ => 'وضع الرؤوس أقلام',
      };

  String get titleLabel => switch (lang) {
        'fr' => 'Titre',
        'en' => 'Title',
        _ => 'العنوان',
      };

  String get tagLabel => switch (lang) {
        'fr' => 'Tag',
        'en' => 'Tag',
        _ => 'الوسم',
      };

  String get noteLabel => switch (lang) {
        'fr' => 'Note courte',
        'en' => 'Short note',
        _ => 'ملاحظة مختصرة',
      };

  String get extractedLabel => switch (lang) {
        'fr' => 'Texte extrait',
        'en' => 'Extracted text',
        _ => 'النص المستخرج',
      };

  String get saveBtn => switch (lang) {
        'fr' => 'Enregistrer',
        'en' => 'Save Card',
        _ => 'حفظ البطاقة',
      };

  String get emptyState => switch (lang) {
        'fr' => 'Aucune carte. Appuyez sur Scanner.',
        'en' => 'No cards yet. Tap Scan Page.',
        _ => 'لا توجد بطاقات بعد. اضغط على مسح صفحة.',
      };

  String get deleteTooltip => switch (lang) {
        'fr' => 'Supprimer',
        'en' => 'Delete',
        _ => 'حذف',
      };

  String get ocrFallbackNotice => switch (lang) {
        'fr' => 'OCR indisponible, saisissez le texte manuellement.',
        'en' => 'OCR unavailable, enter text manually.',
        _ => 'تعذر استخراج النص تلقائياً، يمكنك إدخاله يدوياً.',
      };
}

// ============================================================================
// نموذج البيانات (VaultCard)
// ============================================================================
class VaultCard {
  final int? id;
  final String title;
  final String imagePath;
  final String extractedText;
  final String note;
  final String tag;
  final String lang;
  final int createdAt;

  const VaultCard({
    this.id,
    required this.title,
    required this.imagePath,
    required this.extractedText,
    required this.note,
    required this.tag,
    required this.lang,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'image_path': imagePath,
        'extracted_text': extractedText,
        'note': note,
        'tag': tag,
        'lang': lang,
        'created_at': createdAt,
      };

  factory VaultCard.fromMap(Map<String, dynamic> map) => VaultCard(
        id: map['id'] as int?,
        title: map['title'] as String? ?? '',
        imagePath: map['image_path'] as String? ?? '',
        extractedText: map['extracted_text'] as String? ?? '',
        note: map['note'] as String? ?? '',
        tag: map['tag'] as String? ?? 'general',
        lang: map['lang'] as String? ?? 'ar',
        createdAt: map['created_at'] as int? ?? 0,
      );
}

// ============================================================================
// قاعدة البيانات المحلية (SQLite)
// ============================================================================
class LocalVaultDb {
  static final LocalVaultDb instance = LocalVaultDb._();
  LocalVaultDb._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbDir = await getDatabasesPath();
    final dbPath = p.join(dbDir, 'snaplex_axe_single.db');
    _db = await openDatabase(
      dbPath,
      version: 1,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE cards (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            image_path TEXT NOT NULL,
            extracted_text TEXT NOT NULL,
            note TEXT NOT NULL,
            tag TEXT NOT NULL,
            lang TEXT NOT NULL,
            created_at INTEGER NOT NULL
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_cards_search ON cards(title, extracted_text, note, tag)',
        );
      },
    );
    return _db!;
  }

  Future<int> insertCard(VaultCard card) async {
    final db = await database;
    return db.insert('cards', card.toMap());
  }

  Future<int> deleteCard(VaultCard card) async {
    if (card.id == null) return 0;
    final db = await database;
    final deleted = await db.delete('cards', where: 'id = ?', whereArgs: [card.id]);
    if (card.imagePath.isNotEmpty) {
      final imgFile = File(card.imagePath);
      if (await imgFile.exists()) {
        try {
          await imgFile.delete();
        } catch (_) {
          // تجاهل أخطاء حذف الملف المؤقت
        }
      }
    }
    return deleted;
  }

  Future<List<VaultCard>> searchCards(String query) async {
    final db = await database;
    final clean = query.trim();
    if (clean.isEmpty) {
      final rows = await db.query('cards', orderBy: 'created_at DESC');
      return rows.map(VaultCard.fromMap).toList();
    }
    final pattern = '%$clean%';
    final rows = await db.query(
      'cards',
      where: 'title LIKE ? OR extracted_text LIKE ? OR note LIKE ? OR tag LIKE ?',
      whereArgs: [pattern, pattern, pattern, pattern],
      orderBy: 'created_at DESC',
    );
    return rows.map(VaultCard.fromMap).toList();
  }
}

// ============================================================================
// خدمة استخراج النصوص (OCR) مع حماية من الأعطال
// ============================================================================
class OcrEngine {
  Future<String> extractText(File file, {required String lang}) async {
    // ملاحظة: ML Kit يدعم اللاتينية محلياً بقوة (EN/FR). للعربية يُنصح بإضافة طبقة OCR مخصصة لاحقاً.
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final input = InputImage.fromFile(file);
      final result = await recognizer.processImage(input);
      return result.text.trim();
    } catch (_) {
      return '';
    } finally {
      await recognizer.close();
    }
  }
}

// ============================================================================
// التطبيق الرئيسي والواجهة
// ============================================================================
class SnapLexApp extends StatefulWidget {
  const SnapLexApp({super.key});

  @override
  State<SnapLexApp> createState() => _SnapLexAppState();
}

class _SnapLexAppState extends State<SnapLexApp> {
  String _lang = 'ar';

  @override
  Widget build(BuildContext context) {
    final isRtl = _lang == 'ar';
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: AppBrand.appName,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.indigo,
      ),
      home: Directionality(
        textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
        child: VaultHomePage(
          lang: _lang,
          onLangChanged: (val) => setState(() => _lang = val),
        ),
      ),
    );
  }
}

class VaultHomePage extends StatefulWidget {
  final String lang;
  final ValueChanged<String> onLangChanged;

  const VaultHomePage({
    super.key,
    required this.lang,
    required this.onLangChanged,
  });

  @override
  State<VaultHomePage> createState() => _VaultHomePageState();
}

class _VaultHomePageState extends State<VaultHomePage> {
  final _searchController = TextEditingController();
  final _picker = ImagePicker();
  final _ocr = OcrEngine();

  bool _reviewMode = false;
  bool _loading = false;
  List<VaultCard> _cards = [];

  @override
  void initState() {
    super.initState();
    _refreshCards();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refreshCards() async {
    setState(() => _loading = true);
    try {
      final data = await LocalVaultDb.instance.searchCards(_searchController.text);
      if (!mounted) return;
      setState(() => _cards = data);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<File> _persistImage(File tempFile) async {
    final appDir = await getApplicationDocumentsDirectory();
    final scansDir = Directory(p.join(appDir.path, 'snaplex_scans'));
    if (!await scansDir.exists()) {
      await scansDir.create(recursive: true);
    }
    final ext = p.extension(tempFile.path).isEmpty ? '.jpg' : p.extension(tempFile.path);
    final targetPath = p.join(scansDir.path, 'scan_${DateTime.now().millisecondsSinceEpoch}$ext');
    return tempFile.copy(targetPath);
  }

  Future<void> _scanPage() async {
    final s = AppStrings(widget.lang);
    XFile? picked;
    try {
      picked = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.ocrFallbackNotice)),
      );
      return;
    }
    if (picked == null) return;

    setState(() => _loading = true);
    File savedFile;
    String extracted = '';
    try {
      savedFile = await _persistImage(File(picked.path));
      extracted = await _ocr.extractText(savedFile, lang: widget.lang);
    } finally {
      if (mounted) setState(() => _loading = false);
    }

    if (!mounted) return;
    if (extracted.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.ocrFallbackNotice)),
      );
    }

    final defaultTitle = extracted
        .split('\n')
        .map((e) => e.trim())
        .firstWhere((e) => e.isNotEmpty, orElse: () => AppBrand.appName);

    final titleCtrl = TextEditingController(text: defaultTitle);
    final tagCtrl = TextEditingController(text: 'study');
    final noteCtrl = TextEditingController();
    final textCtrl = TextEditingController(text: extracted);

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: InputDecoration(
                  labelText: s.titleLabel,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: tagCtrl,
                decoration: InputDecoration(
                  labelText: s.tagLabel,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: s.noteLabel,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: textCtrl,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: s.extractedLabel,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.save),
                label: Text(s.saveBtn),
              ),
            ],
          ),
        ),
      ),
    );

    if (confirmed == true) {
      await LocalVaultDb.instance.insertCard(
        VaultCard(
          title: titleCtrl.text.trim().isEmpty ? defaultTitle : titleCtrl.text.trim(),
          imagePath: savedFile.path,
          extractedText: textCtrl.text.trim(),
          note: noteCtrl.text.trim(),
          tag: tagCtrl.text.trim().isEmpty ? 'general' : tagCtrl.text.trim(),
          lang: widget.lang,
          createdAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );
      await _refreshCards();
    } else if (await savedFile.exists()) {
      try {
        await savedFile.delete();
      } catch (_) {}
    }

    titleCtrl.dispose();
    tagCtrl.dispose();
    noteCtrl.dispose();
    textCtrl.dispose();
  }

  void _openCardDialog(VaultCard card) {
    final s = AppStrings(widget.lang);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(card.title),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (card.imagePath.isNotEmpty && File(card.imagePath).existsSync())
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.file(
                    File(card.imagePath),
                    height: 180,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
              const SizedBox(height: 10),
              Chip(label: Text('#${card.tag}')),
              if (card.note.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  '${s.noteLabel}: ${card.note}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
              const SizedBox(height: 8),
              Text(card.extractedText.isEmpty ? '—' : card.extractedText),
            ],
          ),
        ),
        actions: [
          if (card.id != null)
            TextButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await LocalVaultDb.instance.deleteCard(card);
                await _refreshCards();
              },
              child: Text(s.deleteTooltip),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.lang);

    return Scaffold(
      appBar: AppBar(
        title: Text('${AppBrand.appName} • ${s.vaultTitle}'),
        actions: [
          IconButton(
            tooltip: s.reviewMode,
            icon: Icon(_reviewMode ? Icons.visibility_off : Icons.list_alt),
            onPressed: () => setState(() => _reviewMode = !_reviewMode),
          ),
          DropdownButton<String>(
            value: widget.lang,
            underline: const SizedBox.shrink(),
            items: const [
              DropdownMenuItem(value: 'ar', child: Text('AR')),
              DropdownMenuItem(value: 'en', child: Text('EN')),
              DropdownMenuItem(value: 'fr', child: Text('FR')),
            ],
            onChanged: (v) {
              if (v != null) widget.onLangChanged(v);
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => _refreshCards(),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: s.searchHint,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          if (_loading) const LinearProgressIndicator(),
          Expanded(
            child: _cards.isEmpty
                ? Center(child: Text(s.emptyState))
                : ListView.builder(
                    itemCount: _cards.length,
                    itemBuilder: (_, i) {
                      final card = _cards[i];
                      return Card(
                        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        child: ListTile(
                          onTap: () => _openCardDialog(card),
                          title: Text(card.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: _reviewMode
                              ? Text('[${card.tag}] ${card.note.isEmpty ? "—" : card.note}')
                              : Text(card.extractedText, maxLines: 3, overflow: TextOverflow.ellipsis),
                          trailing: const Icon(Icons.chevron_right),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          '${AppBrand.studio} — ${AppBrand.developer}',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _scanPage,
        icon: const Icon(Icons.camera_alt),
        label: Text(s.scanBtn),
      ),
    );
  }
}
