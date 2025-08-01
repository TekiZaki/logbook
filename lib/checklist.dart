// lib/checklist.dart (optimized)
import 'package:flutter/material.dart';
import 'package:logbook/main.dart'; // Import for DatabaseHelper

// --- Models ---

class ChecklistItem {
  int? id;
  int categoryId;
  String name;
  bool isChecked;

  ChecklistItem({
    this.id,
    required this.categoryId,
    required this.name,
    this.isChecked = false,
  });

  Map<String, dynamic> toMapForDb() {
    return {
      'id': id,
      'category_id': categoryId,
      'name': name,
      'is_checked': isChecked ? 1 : 0,
    };
  }

  factory ChecklistItem.fromMap(Map<String, dynamic> map) {
    return ChecklistItem(
      id: map['id'],
      categoryId: map['category_id'],
      name: map['name'],
      isChecked: map['is_checked'] == 1,
    );
  }
}

class ChecklistCategory {
  int? id;
  String title;
  List<ChecklistItem> items;

  ChecklistCategory({
    this.id,
    required this.title,
    required this.items,
  });

  factory ChecklistCategory.fromMap(Map<String, dynamic> map) {
    return ChecklistCategory(
      id: map['id'],
      title: map['title'],
      items: [],
    );
  }
}

// OPTIMIZATION: Enum for filter state
enum ChecklistFilter { all, checked, unchecked }

class ChecklistPage extends StatefulWidget {
  const ChecklistPage({super.key});

  @override
  State<ChecklistPage> createState() => _ChecklistPageState();
}

class _ChecklistPageState extends State<ChecklistPage> {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  bool _isLoading = true;
  List<Object> _flatList = [];
  ChecklistFilter _currentFilter = ChecklistFilter.all; // Current filter state

  @override
  void initState() {
    super.initState();
    _loadChecklist();
  }

  // OPTIMIZATION: Added try-catch-finally for robust error handling.
  Future<void> _loadChecklist() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      var categories = await _dbHelper.getChecklist();

      if (categories.isEmpty) {
        await _dbHelper.insertDefaultChecklistData(_getDefaultKknItems());
        categories = await _dbHelper.getChecklist();
      }

      // OPTIMIZATION: Create flattened list with filter logic applied.
      _buildFlatList(categories);
    } catch (e, s) {
      debugPrint("Error loading checklist: $e\n$s");
      if (mounted) {
        _showErrorSnackbar('Error loading checklist: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _buildFlatList(List<ChecklistCategory> categories) {
    final newFlatList = <Object>[];
    for (var category in categories) {
      // Apply filter to items
      final filteredItems = category.items.where((item) {
        switch (_currentFilter) {
          case ChecklistFilter.checked:
            return item.isChecked;
          case ChecklistFilter.unchecked:
            return !item.isChecked;
          case ChecklistFilter.all:
          default:
            return true;
        }
      }).toList();

      // Only add category header if it has visible items after filtering
      if (filteredItems.isNotEmpty) {
        newFlatList.add(category);
        newFlatList.addAll(filteredItems);
      }
    }
    setState(() => _flatList = newFlatList);
  }

  void _toggleItemChecked(ChecklistItem item) async {
    setState(() => item.isChecked = !item.isChecked);
    await _dbHelper.updateItem(item);
    // OPTIMIZATION: Re-apply filter after checking/unchecking an item
    _loadChecklist();
  }

  // --- CRUD Operations with User Feedback ---

  Future<void> _addCategory() async {
    String? newCategoryTitle = await _showTextInputDialog(context,
        title: 'Add New Category', hint: 'Category Title');
    if (newCategoryTitle != null && newCategoryTitle.trim().isNotEmpty) {
      await _dbHelper.addCategory(newCategoryTitle.trim());
      _showSuccessSnackbar('Category "${newCategoryTitle.trim()}" added.');
      _loadChecklist();
    }
  }

  Future<void> _editCategory(ChecklistCategory category) async {
    String? editedTitle = await _showTextInputDialog(context,
        title: 'Edit Category',
        initialValue: category.title,
        hint: 'Category Title');
    if (editedTitle != null && editedTitle.trim().isNotEmpty) {
      category.title = editedTitle.trim();
      await _dbHelper.updateCategory(category);
      _showSuccessSnackbar('Category updated.');
      setState(() {}); // Just update state, no need to reload
    }
  }

  Future<void> _deleteCategory(int categoryId) async {
    final bool? confirm = await _showConfirmDialog(context,
        title: 'Delete Category',
        content:
            'Are you sure? This will also delete all items in this category.');
    if (confirm == true) {
      await _dbHelper.deleteCategory(categoryId);
      _showSuccessSnackbar('Category deleted.');
      _loadChecklist();
    }
  }

  Future<void> _addItem(int categoryId) async {
    String? newItemName = await _showTextInputDialog(context,
        title: 'Add New Item', hint: 'Item Name');
    if (newItemName != null && newItemName.trim().isNotEmpty) {
      await _dbHelper.addItem(categoryId, newItemName.trim());
      _showSuccessSnackbar('Item added.');
      _loadChecklist();
    }
  }

  Future<void> _editItem(ChecklistItem item) async {
    String? editedName = await _showTextInputDialog(context,
        title: 'Edit Item', initialValue: item.name, hint: 'Item Name');
    if (editedName != null && editedName.trim().isNotEmpty) {
      item.name = editedName.trim();
      await _dbHelper.updateItem(item);
      _showSuccessSnackbar('Item updated.');
      setState(() {});
    }
  }

  Future<void> _deleteItem(int itemId) async {
    final bool? confirm = await _showConfirmDialog(context,
        title: 'Delete Item',
        content: 'Are you sure you want to delete this item?');
    if (confirm == true) {
      await _dbHelper.deleteItem(itemId);
      _showSuccessSnackbar('Item deleted.');
      _loadChecklist();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('KKN Checklist'),
        actions: [
          // OPTIMIZATION: Added filter button
          PopupMenuButton<ChecklistFilter>(
            icon: const Icon(Icons.filter_alt_outlined),
            tooltip: 'Filter Items',
            onSelected: (ChecklistFilter result) {
              if (_currentFilter != result) {
                _currentFilter = result;
                _loadChecklist();
              }
            },
            itemBuilder: (BuildContext context) =>
                <PopupMenuEntry<ChecklistFilter>>[
              const PopupMenuItem<ChecklistFilter>(
                  value: ChecklistFilter.all, child: Text('Show All')),
              const PopupMenuItem<ChecklistFilter>(
                  value: ChecklistFilter.unchecked,
                  child: Text('Show Unchecked')),
              const PopupMenuItem<ChecklistFilter>(
                  value: ChecklistFilter.checked, child: Text('Show Checked')),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.add_circle_outline),
            tooltip: 'Add New Category',
            onPressed: _addCategory,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _flatList.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.checklist_rtl,
                          size: 80, color: Colors.grey.shade400),
                      const SizedBox(height: 16),
                      Text(
                        _currentFilter == ChecklistFilter.all
                            ? 'No categories yet'
                            : 'No items match the filter',
                        style: TextStyle(
                            fontSize: 18, color: Colors.grey.shade600),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _currentFilter == ChecklistFilter.all
                            ? 'Tap the + button to add a category'
                            : 'Change the filter to see more items',
                        style: TextStyle(color: Colors.grey.shade600),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(8.0),
                  itemCount: _flatList.length,
                  itemBuilder: (context, index) {
                    final item = _flatList[index];
                    if (item is ChecklistCategory)
                      return _buildCategoryHeader(item);
                    if (item is ChecklistItem) return _buildChecklistItem(item);
                    return const SizedBox.shrink();
                  },
                ),
    );
  }

  Widget _buildCategoryHeader(ChecklistCategory category) {
    return Padding(
      padding:
          const EdgeInsets.only(top: 16.0, left: 8.0, right: 8.0, bottom: 4.0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              category.title.toUpperCase(),
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  backgroundColor: Theme.of(context).primaryColor),
            ),
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'add_item') _addItem(category.id!);
              if (value == 'edit_category') _editCategory(category);
              if (value == 'delete_category') _deleteCategory(category.id!);
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'add_item', child: Text('Add Item')),
              PopupMenuItem(
                  value: 'edit_category', child: Text('Edit Category')),
              PopupMenuItem(
                  value: 'delete_category', child: Text('Delete Category')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildChecklistItem(ChecklistItem item) {
    return Card(
      // OPTIMIZATION: Key for efficient list updates.
      key: ValueKey(item.id),
      elevation: 2,
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: ListTile(
        leading: Checkbox(
          value: item.isChecked,
          onChanged: (newValue) => _toggleItemChecked(item),
          activeColor: Theme.of(context).primaryColor,
        ),
        title: Text(
          item.name,
          style: TextStyle(
            decoration: item.isChecked
                ? TextDecoration.lineThrough
                : TextDecoration.none,
            color: item.isChecked ? Colors.grey : null,
          ),
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (value) {
            if (value == 'edit_item') _editItem(item);
            if (value == 'delete_item') _deleteItem(item.id!);
          },
          itemBuilder: (context) => const [
            PopupMenuItem(value: 'edit_item', child: Text('Edit Item')),
            PopupMenuItem(value: 'delete_item', child: Text('Delete Item')),
          ],
        ),
        onTap: () => _toggleItemChecked(item),
      ),
    );
  }

  // --- Utility Widgets & Functions ---

  void _showSuccessSnackbar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  void _showErrorSnackbar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<String?> _showTextInputDialog(BuildContext context,
      {required String title, String? initialValue, String? hint}) {
    TextEditingController controller =
        TextEditingController(text: initialValue);
    return showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(hintText: hint)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: const Text('OK')),
        ],
      ),
    );
  }

  Future<bool?> _showConfirmDialog(BuildContext context,
      {required String title, required String content}) {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(content),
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
  }

  // --- Default Data ---
  List<ChecklistCategory> _getDefaultKknItems() {
    return [
      ChecklistCategory(title: 'KEBUTUHAN WAJIB PRIBADI', items: [
        ChecklistItem(name: 'Obat pribadi', categoryId: 0),
        ChecklistItem(name: 'Deodorant', categoryId: 0),
        ChecklistItem(name: 'Parfum', categoryId: 0),
        ChecklistItem(name: 'Tisu basah & kering', categoryId: 0),
        ChecklistItem(name: 'Sisir', categoryId: 0),
        ChecklistItem(name: 'Buku & ATK', categoryId: 0),
        ChecklistItem(name: 'Laptop & Charger', categoryId: 0),
        ChecklistItem(name: 'Sandal (wajib)', categoryId: 0),
      ]),
      ChecklistCategory(title: 'KEBUTUHAN PAKAIAN', items: [
        ChecklistItem(name: 'Almamater', categoryId: 1),
        ChecklistItem(name: 'Kemeja (minimal 2)', categoryId: 1),
        ChecklistItem(name: 'Kaos (minimal 5)', categoryId: 1),
        ChecklistItem(name: 'Baju batik (wajib 1)', categoryId: 1),
        ChecklistItem(name: 'Celana training/tidur', categoryId: 1),
        ChecklistItem(name: 'Celana formal', categoryId: 1),
        ChecklistItem(name: 'Jaket', categoryId: 1),
      ]),
      ChecklistCategory(title: 'PERLENGKAPAN KAMAR MANDI', items: [
        ChecklistItem(name: 'Sabun mandi', categoryId: 2),
        ChecklistItem(name: 'Shampo', categoryId: 2),
        ChecklistItem(name: 'Sikat gigi & odol', categoryId: 2),
        ChecklistItem(name: 'Handuk', categoryId: 2),
        ChecklistItem(name: 'Sabun cuci & pewangi', categoryId: 2),
        ChecklistItem(name: 'Gantungan baju', categoryId: 2),
      ]),
      ChecklistCategory(title: 'PERLENGKAPAN LAINNYA', items: [
        ChecklistItem(name: 'Kasur lipat (jaga-jaga)', categoryId: 3),
        ChecklistItem(name: 'Bantal & Selimut', categoryId: 3),
        ChecklistItem(name: 'Sarung & Sajadah', categoryId: 3),
        ChecklistItem(name: 'Botol Minum & Alat Makan', categoryId: 3),
      ]),
    ];
  }
}
