// lib/main.dart (optimized)
// pubspec.yaml dependencies needed:
// dependencies:
//   flutter:
//     sdk: flutter
//   sqflite: ^2.3.0
//   path: ^1.8.3
//   intl: ^0.18.1

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import 'package:intl/intl.dart';
import 'package:logbook/checklist.dart'; // Import the checklist page

void main() {
  // Ensure Flutter bindings are initialized for database operations before runApp
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const LogbookApp());
}

class LogbookApp extends StatelessWidget {
  const LogbookApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Logbook App',
      // OPTIMIZATION: Added light theme, dark theme, and system theme mode
      theme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
        brightness: Brightness.light,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.blue,
          foregroundColor: Colors.white,
        ),
      ),
      darkTheme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
        brightness: Brightness.dark,
        appBarTheme: AppBarTheme(
          backgroundColor: Colors.grey[900],
          foregroundColor: Colors.white,
        ),
        chipTheme: ChipThemeData(
          backgroundColor: Colors.blue.shade900,
          labelStyle: TextStyle(color: Colors.white.withOpacity(0.9)),
        ),
      ),
      themeMode: ThemeMode.system, // Automatically adapts to system theme
      home: const LogbookHomePage(),
    );
  }
}

// Database Helper Class
class DatabaseHelper {
  // OPTIMIZATION: Singleton pattern already correctly implemented.
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  factory DatabaseHelper() => _instance;
  DatabaseHelper._internal();

  static Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    String path = p.join(await getDatabasesPath(), 'logbook.db');
    return await openDatabase(
      path,
      // OPTIMIZATION: Bumped version to 3 for new schema changes (indexing).
      version: 3,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await _createLogbookTables(db);
    await _createChecklistTables(db);
    // OPTIMIZATION: Create indexes on first creation as well.
    await _createIndexes(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _createChecklistTables(db);
    }
    // OPTIMIZATION: Create indexes when upgrading from a version before 3.
    if (oldVersion < 3) {
      await _createIndexes(db);
    }
  }

  Future<void> _createLogbookTables(Database db) async {
    await db.execute('''
      CREATE TABLE entries(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        content TEXT NOT NULL,
        category TEXT NOT NULL,
        date TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> _createChecklistTables(Database db) async {
    await db.execute('''
      CREATE TABLE checklist_categories(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        sort_order INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE checklist_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        category_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        is_checked INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (category_id) REFERENCES checklist_categories (id) ON DELETE CASCADE
      )
    ''');
  }

  // OPTIMIZATION: Added method to create indexes for faster queries.
  Future<void> _createIndexes(Database db) async {
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_entries_category ON entries(category)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_items_category_id ON checklist_items(category_id)');
  }

  // --- Logbook CRUD ---

  Future<int> insertEntry(LogEntry entry) async {
    final db = await database;
    return await db.insert('entries', entry.toMap());
  }

  Future<List<LogEntry>> getAllEntries() async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'entries',
      orderBy: 'created_at DESC',
    );
    return List.generate(maps.length, (i) => LogEntry.fromMap(maps[i]));
  }

  Future<List<LogEntry>> getEntriesByCategory(String category) async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'entries',
      where: 'category = ?',
      whereArgs: [category],
      orderBy: 'created_at DESC',
    );
    return List.generate(maps.length, (i) => LogEntry.fromMap(maps[i]));
  }

  Future<LogEntry?> getEntry(int id) async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'entries',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (maps.isNotEmpty) {
      return LogEntry.fromMap(maps.first);
    }
    return null;
  }

  Future<int> updateEntry(LogEntry entry) async {
    final db = await database;
    return await db.update(
      'entries',
      entry.toMap(),
      where: 'id = ?',
      whereArgs: [entry.id],
    );
  }

  Future<int> deleteEntry(int id) async {
    final db = await database;
    return await db.delete(
      'entries',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<String>> getCategories() async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.rawQuery(
      'SELECT DISTINCT category FROM entries WHERE category IS NOT NULL AND category != "" ORDER BY category',
    );
    return maps.map((map) => map['category'] as String).toList();
  }

  // --- Checklist CRUD Methods ---
  // Note: Using a transaction is correct here because we need the returned
  // categoryId for the subsequent item inserts. A batch operation would not work.
  Future<void> insertDefaultChecklistData(
      List<ChecklistCategory> defaultCategories) async {
    final db = await database;
    await db.transaction((txn) async {
      int sortOrder = 0;
      for (var category in defaultCategories) {
        final categoryId = await txn.insert('checklist_categories',
            {'title': category.title, 'sort_order': sortOrder++});
        for (var item in category.items) {
          await txn.insert('checklist_items', {
            'category_id': categoryId,
            'name': item.name,
            'is_checked': 0,
          });
        }
      }
    });
  }

  Future<List<ChecklistCategory>> getChecklist() async {
    final db = await database;
    final List<Map<String, dynamic>> categoryMaps =
        await db.query('checklist_categories', orderBy: 'sort_order ASC');
    final List<Map<String, dynamic>> itemMaps =
        await db.query('checklist_items');

    List<ChecklistItem> allItems =
        itemMaps.map((map) => ChecklistItem.fromMap(map)).toList();

    return categoryMaps.map((catMap) {
      final category = ChecklistCategory.fromMap(catMap);
      category.items =
          allItems.where((item) => item.categoryId == category.id).toList();
      return category;
    }).toList();
  }

  Future<ChecklistCategory> addCategory(String title) async {
    final db = await database;
    final maxOrderResult = await db.rawQuery(
        'SELECT MAX(sort_order) as max_order FROM checklist_categories');
    final maxOrder = (maxOrderResult.first['max_order'] as int?) ?? -1;

    final id = await db.insert(
        'checklist_categories', {'title': title, 'sort_order': maxOrder + 1});
    return ChecklistCategory(id: id, title: title, items: []);
  }

  Future<void> updateCategory(ChecklistCategory category) async {
    final db = await database;
    await db.update('checklist_categories', {'title': category.title},
        where: 'id = ?', whereArgs: [category.id]);
  }

  Future<void> deleteCategory(int categoryId) async {
    final db = await database;
    await db.delete('checklist_categories',
        where: 'id = ?', whereArgs: [categoryId]);
  }

  Future<ChecklistItem> addItem(int categoryId, String name) async {
    final db = await database;
    final id = await db.insert('checklist_items',
        {'category_id': categoryId, 'name': name, 'is_checked': 0});
    return ChecklistItem(
        id: id, categoryId: categoryId, name: name, isChecked: false);
  }

  Future<void> updateItem(ChecklistItem item) async {
    final db = await database;
    await db.update('checklist_items', item.toMapForDb(),
        where: 'id = ?', whereArgs: [item.id]);
  }

  Future<void> deleteItem(int itemId) async {
    final db = await database;
    await db.delete('checklist_items', where: 'id = ?', whereArgs: [itemId]);
  }
}

// Model Class
class LogEntry {
  final int? id;
  final String title;
  final String content;
  final String category;
  final DateTime date;
  final DateTime createdAt;

  LogEntry({
    this.id,
    required this.title,
    required this.content,
    required this.category,
    required this.date,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'content': content,
      'category': category,
      'date': date.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory LogEntry.fromMap(Map<String, dynamic> map) {
    return LogEntry(
      id: map['id'],
      title: map['title'],
      content: map['content'],
      category: map['category'] ?? '',
      date: DateTime.parse(map['date']),
      createdAt: DateTime.parse(map['created_at']),
    );
  }
}

// Home Page
class LogbookHomePage extends StatefulWidget {
  const LogbookHomePage({super.key});

  @override
  State<LogbookHomePage> createState() => _LogbookHomePageState();
}

class _LogbookHomePageState extends State<LogbookHomePage> {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  List<LogEntry> _entries = [];
  List<String> _categories = [];
  String? _selectedCategory;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _refreshData();
  }

  // OPTIMIZATION: Added try-catch-finally block for robust error handling.
  Future<void> _refreshData() async {
    setState(() => _isLoading = true);
    try {
      await Future.wait([_loadCategories(), _loadEntries()]);
    } catch (e, s) {
      debugPrint("Error refreshing data: $e\n$s");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Failed to load data: $e'),
              backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadEntries() async {
    List<LogEntry> entries;
    if (_selectedCategory == null || _selectedCategory == 'All') {
      entries = await _dbHelper.getAllEntries();
    } else {
      if (_selectedCategory == 'No Category') {
        final db = await _dbHelper.database;
        final List<Map<String, dynamic>> maps = await db.rawQuery(
          'SELECT * FROM entries WHERE category IS NULL OR category = "" ORDER BY created_at DESC',
        );
        entries = List.generate(maps.length, (i) => LogEntry.fromMap(maps[i]));
      } else {
        entries = await _dbHelper.getEntriesByCategory(_selectedCategory!);
      }
    }
    if (mounted) {
      setState(() => _entries = entries);
    }
  }

  Future<void> _loadCategories() async {
    final categories = await _dbHelper.getCategories();
    if (mounted) {
      setState(() {
        _categories = ['All', ...categories, 'No Category'];
        if (_selectedCategory == null) _selectedCategory = 'All';
      });
    }
  }

  void _navigateToAddEntry() async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (context) => const AddEditEntryPage()),
    );
    if (result == true) _refreshData();
  }

  void _navigateToEditEntry(LogEntry entry) async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (context) => AddEditEntryPage(entry: entry)),
    );
    if (result == true) _refreshData();
  }

  void _navigateToChecklist() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const ChecklistPage()),
    );
  }

  void _deleteEntry(LogEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Entry'),
        content: Text('Are you sure you want to delete "${entry.title}"?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _dbHelper.deleteEntry(entry.id!);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Entry deleted successfully')),
      );
      _refreshData();
    }
  }

  Future<void> _navigateToViewEntry(LogEntry entry) async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (context) => ViewEntryPage(entry: entry)),
    );
    if (result == true) _refreshData();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Logbook'),
        actions: [
          IconButton(
            icon: const Icon(Icons.check_box_outlined),
            tooltip: 'KKN Checklist',
            onPressed: _navigateToChecklist,
          ),
          if (_categories.isNotEmpty)
            PopupMenuButton<String>(
              initialValue: _selectedCategory,
              icon: const Icon(Icons.filter_list),
              onSelected: (category) {
                setState(() => _selectedCategory = category);
                _loadEntries();
              },
              itemBuilder: (context) => _categories
                  .map((category) => PopupMenuItem(
                        value: category,
                        child: Text(category),
                      ))
                  .toList(),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _entries.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.book_outlined,
                          size: 80, color: Colors.grey.shade400),
                      const SizedBox(height: 16),
                      Text('No entries yet',
                          style: TextStyle(
                              fontSize: 18, color: Colors.grey.shade600)),
                      const SizedBox(height: 8),
                      Text('Tap the + button to create your first entry',
                          style: TextStyle(color: Colors.grey.shade600)),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _refreshData,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(8),
                    itemCount: _entries.length,
                    itemBuilder: (context, index) {
                      final entry = _entries[index];
                      return Card(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        child: ListTile(
                          title: Text(entry.title,
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 4),
                              Text(entry.content,
                                  maxLines: 2, overflow: TextOverflow.ellipsis),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  if (entry.category.isNotEmpty)
                                    Padding(
                                      padding:
                                          const EdgeInsets.only(right: 8.0),
                                      child: Chip(
                                        label: Text(entry.category,
                                            style:
                                                const TextStyle(fontSize: 12)),
                                        materialTapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        padding: const EdgeInsets.all(4),
                                      ),
                                    ),
                                  const Spacer(),
                                  Text(
                                    DateFormat('MMM dd, yyyy HH:mm')
                                        .format(entry.date),
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey.shade600),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          trailing: PopupMenuButton<String>(
                            onSelected: (value) {
                              if (value == 'edit') _navigateToEditEntry(entry);
                              if (value == 'delete') _deleteEntry(entry);
                            },
                            itemBuilder: (context) => const [
                              PopupMenuItem(
                                value: 'edit',
                                child: Row(children: [
                                  Icon(Icons.edit, size: 20),
                                  SizedBox(width: 8),
                                  Text('Edit'),
                                ]),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Row(children: [
                                  Icon(Icons.delete,
                                      size: 20, color: Colors.red),
                                  SizedBox(width: 8),
                                  Text('Delete',
                                      style: TextStyle(color: Colors.red)),
                                ]),
                              ),
                            ],
                          ),
                          onTap: () => _navigateToViewEntry(entry),
                        ),
                      );
                    },
                  ),
                ),
      floatingActionButton: FloatingActionButton(
        onPressed: _navigateToAddEntry,
        tooltip: 'Add new entry',
        child: const Icon(Icons.add),
      ),
    );
  }
}

// Add/Edit Entry Page
class AddEditEntryPage extends StatefulWidget {
  final LogEntry? entry;

  const AddEditEntryPage({super.key, this.entry});

  @override
  State<AddEditEntryPage> createState() => _AddEditEntryPageState();
}

class _AddEditEntryPageState extends State<AddEditEntryPage> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  final _categoryController = TextEditingController();
  final DatabaseHelper _dbHelper = DatabaseHelper();
  DateTime _selectedDateTime = DateTime.now();
  List<String> _existingCategories = [];

  @override
  void initState() {
    super.initState();
    _loadCategories();
    if (widget.entry != null) {
      _titleController.text = widget.entry!.title;
      _contentController.text = widget.entry!.content;
      _categoryController.text = widget.entry!.category;
      _selectedDateTime = widget.entry!.date;
    }
  }

  Future<void> _loadCategories() async {
    final categories = await _dbHelper.getCategories();
    if (mounted) setState(() => _existingCategories = categories);
  }

  Future<void> _selectDateAndTime() async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _selectedDateTime,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (pickedDate == null) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_selectedDateTime),
    );
    if (pickedTime == null || !mounted) return;

    setState(() {
      _selectedDateTime = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
    });
  }

  Future<void> _saveEntry() async {
    if (!_formKey.currentState!.validate()) return;

    final entry = LogEntry(
      id: widget.entry?.id,
      title: _titleController.text.trim(),
      content: _contentController.text.trim(),
      category: _categoryController.text.trim(),
      date: _selectedDateTime,
      createdAt: widget.entry?.createdAt ?? DateTime.now(),
    );

    String message;
    if (widget.entry == null) {
      await _dbHelper.insertEntry(entry);
      message = 'Entry created successfully';
    } else {
      await _dbHelper.updateEntry(entry);
      message = 'Entry updated successfully';
    }

    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
      Navigator.of(context).pop(true);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    _categoryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.entry == null ? 'Add Entry' : 'Edit Entry'),
        actions: [
          TextButton(
            onPressed: _saveEntry,
            child: Text('SAVE',
                style: TextStyle(
                    color: Theme.of(context).appBarTheme.foregroundColor)),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.title),
                ),
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? 'Please enter a title'
                    : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _categoryController,
                decoration: InputDecoration(
                  labelText: 'Category (Optional)',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.category),
                  suffixIcon: _existingCategories.isNotEmpty
                      ? PopupMenuButton<String>(
                          icon: const Icon(Icons.arrow_drop_down),
                          onSelected: (category) =>
                              _categoryController.text = category,
                          itemBuilder: (context) => _existingCategories
                              .map((c) =>
                                  PopupMenuItem(value: c, child: Text(c)))
                              .toList(),
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 16),
              InkWell(
                onTap: _selectDateAndTime,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Date & Time',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.calendar_today),
                  ),
                  child: Text(DateFormat('MMMM dd, yyyy HH:mm')
                      .format(_selectedDateTime)),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _contentController,
                decoration: const InputDecoration(
                  labelText: 'Content',
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
                maxLines: 10,
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? 'Please enter content'
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// View Entry Page
class ViewEntryPage extends StatelessWidget {
  final LogEntry entry;

  const ViewEntryPage({super.key, required this.entry});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('View Entry'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit),
            onPressed: () async {
              final result = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (context) => AddEditEntryPage(entry: entry),
                ),
              );
              if (result == true && context.mounted) {
                // Pop this page and signal the home page to refresh.
                Navigator.of(context).pop(true);
              }
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // MODIFIED: Menggunakan SelectableText agar judul bisa disalin.
            SelectableText(
              entry.title,
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
              // Anda bisa menambahkan toolbarOptions untuk mengontrol aksi (cut, copy, paste, select all)
              toolbarOptions: const ToolbarOptions(copy: true, selectAll: true),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                if (entry.category.isNotEmpty)
                  Chip(label: Text(entry.category)),
                const Spacer(),
                // Teks tanggal biasanya tidak perlu disalin, jadi biarkan sebagai Text biasa.
                Text(
                  DateFormat('MMMM dd, yyyy HH:mm').format(entry.date),
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: Colors.grey.shade600),
                ),
              ],
            ),
            const SizedBox(height: 24),
            // MODIFIED: Menggunakan SelectableText agar konten bisa disalin.
            SelectableText(
              entry.content,
              style:
                  Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.5),
              toolbarOptions: const ToolbarOptions(
                  copy: true, selectAll: true, cut: false, paste: false),
            ),
            const SizedBox(height: 24),
            const Divider(),
            // Teks tanggal pembuatan juga bisa dibuat selectable jika diinginkan.
            SelectableText(
              'Created: ${DateFormat('MMM dd, yyyy - HH:mm').format(entry.createdAt)}',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: Colors.grey.shade600),
              toolbarOptions: const ToolbarOptions(copy: true, selectAll: true),
            ),
          ],
        ),
      ),
    );
  }
}
