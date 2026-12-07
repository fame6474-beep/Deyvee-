import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../services/image_upload_helper.dart';
import '../state/pos_store.dart';

/// Shared helper to render a dish photo from bundled asset (`assets/...`),
/// LAN PC disk path (`/dish_images/...`), or network URL (`https://...`),
/// with zero base64 database storage.
class DishImage extends StatelessWidget {
  final Product product;
  final double iconSize;

  const DishImage({
    super.key,
    required this.product,
    this.iconSize = 40,
  });

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      color: const Color(0xFFF1F5F9),
      child: Center(
        child: Icon(
          Icons.restaurant,
          size: iconSize,
          color: const Color(0xFF64748B),
        ),
      ),
    );

    final url = product.imageUrl?.trim();
    final hasBundledAsset = !product.id.startsWith('D-');

    if (url != null && url.isNotEmpty) {
      if (url.startsWith('assets/')) {
        return Image.asset(
          url,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, _, _) => fallback,
        );
      }

      if (url.startsWith('data:image')) {
        return hasBundledAsset
            ? Image.asset(
                'assets/images/${product.id}.jpg',
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
                errorBuilder: (_, _, _) => fallback,
              )
            : fallback;
      }

      var resolvedUrl = url;
      if (url.startsWith('/')) {
        try {
          resolvedUrl =
              context.read<POSStore>().localSync.resolveAssetUrl(url);
        } catch (_) {
          resolvedUrl = Uri.base.resolve(url).toString();
        }
      }

      return Image.network(
        resolvedUrl,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, _, _) => hasBundledAsset
            ? Image.asset(
                'assets/images/${product.id}.jpg',
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
                errorBuilder: (_, _, _) => fallback,
              )
            : fallback,
      );
    }

    if (!hasBundledAsset) {
      return fallback;
    }

    return Image.asset(
      'assets/images/${product.id}.jpg',
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (_, _, _) => fallback,
    );
  }
}

class AdminDishDialog extends StatefulWidget {
  final Product? existing;

  const AdminDishDialog({super.key, this.existing});

  static Future<void> show(BuildContext context, {Product? existing}) {
    return showDialog(
      context: context,
      builder: (_) => AdminDishDialog(existing: existing),
    );
  }

  @override
  State<AdminDishDialog> createState() => _AdminDishDialogState();
}

class _AdminDishDialogState extends State<AdminDishDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _stockCtrl;
  late final TextEditingController _maxStockCtrl;
  late final TextEditingController _unitCtrl;
  late final TextEditingController _customCategoryCtrl;
  late final TextEditingController _imageUrlCtrl;
  late final TextEditingController _shortCodeCtrl;

  late String _selectedCategory;
  late bool _isVeg;
  late bool _isFavorite;
  bool _addingNewCategory = false;
  bool _saving = false;
  late List<ProductVariant> _variants;
  late List<ProductAddon> _addons;
  late List<RecipeIngredientUsage> _recipe;

  final _variantNameCtrl = TextEditingController();
  final _variantPriceCtrl = TextEditingController();
  final _addonNameCtrl = TextEditingController();
  final _addonPriceCtrl = TextEditingController();
  String? _selectedRecipeIngId;
  final _recipeQtyCtrl = TextEditingController(text: '0.20');

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    _nameCtrl = TextEditingController(text: p?.name ?? '');
    _priceCtrl = TextEditingController(
        text: p != null ? p.price.toStringAsFixed(0) : '');
    _stockCtrl = TextEditingController(text: '${p?.stockLeft ?? 30}');
    _maxStockCtrl = TextEditingController(text: '${p?.maxStock ?? 60}');
    _unitCtrl = TextEditingController(text: p?.unit ?? 'pcs');
    _customCategoryCtrl = TextEditingController();
    _imageUrlCtrl = TextEditingController(text: p?.imageUrl ?? '');
    _shortCodeCtrl = TextEditingController(text: p?.shortCode ?? '');

    final categories = context
        .read<POSStore>()
        .restaurantCategories
        .where((c) => c != 'All')
        .toList();
    if (p != null && categories.contains(p.category)) {
      _selectedCategory = p.category;
    } else if (categories.isNotEmpty) {
      _selectedCategory = categories.first;
    } else {
      _selectedCategory = 'Kerala Specials';
    }
    _isVeg = p?.isVeg ?? true;
    _isFavorite = p?.isFavorite ?? false;
    _variants = List<ProductVariant>.from(p?.variants ?? []);
    _addons = List<ProductAddon>.from(p?.addons ?? []);
    _recipe = List<RecipeIngredientUsage>.from(p?.recipe ?? []);
    final raws = context.read<POSStore>().rawIngredients;
    if (raws.isNotEmpty) {
      _selectedRecipeIngId = raws.first.id;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _priceCtrl.dispose();
    _stockCtrl.dispose();
    _maxStockCtrl.dispose();
    _unitCtrl.dispose();
    _customCategoryCtrl.dispose();
    _imageUrlCtrl.dispose();
    _shortCodeCtrl.dispose();
    _variantNameCtrl.dispose();
    _variantPriceCtrl.dispose();
    _addonNameCtrl.dispose();
    _addonPriceCtrl.dispose();
    _recipeQtyCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickFromGallery() async {
    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Select Dish Photo (Zero DB Cost)'),
        content: SizedBox(
          width: 480,
          height: 360,
          child: GridView.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemCount: POSStore.bundledDishAssetPaths.length,
            itemBuilder: (_, idx) {
              final assetPath = POSStore.bundledDishAssetPaths[idx];
              return InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => Navigator.pop(ctx, assetPath),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _imageUrlCtrl.text.trim() == assetPath
                          ? const Color(0xFF1E40AF)
                          : const Color(0xFFE2E8F0),
                      width: _imageUrlCtrl.text.trim() == assetPath ? 2.5 : 1,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(7),
                    child: Image.asset(assetPath, fit: BoxFit.cover),
                  ),
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (chosen != null && mounted) {
      setState(() => _imageUrlCtrl.text = chosen);
    }
  }

  Future<void> _uploadToPcDisk() async {
    final picked = await pickLocalImageFile();
    if (picked == null || !mounted) return;
    final store = context.read<POSStore>();
    final diskPath =
        await store.localSync.uploadDishImage(picked.bytes, picked.filename);
    if (!mounted) return;
    if (diskPath != null) {
      setState(() => _imageUrlCtrl.text = diskPath);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Saved photo as real file on PC: $diskPath'),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            'PC LAN Hub not connected for disk upload. Pick from Bundled Gallery or paste an https:// image URL (no base64 stored).',
          ),
        ),
      );
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final store = context.read<POSStore>();
    final category = _addingNewCategory
        ? _customCategoryCtrl.text.trim()
        : _selectedCategory;
    if (category.isEmpty) return;

    setState(() => _saving = true);
    final price = double.parse(_priceCtrl.text.trim());
    final stock = int.parse(_stockCtrl.text.trim());
    final maxStock = int.parse(_maxStockCtrl.text.trim());

    bool ok = false;
    if (widget.existing == null) {
      final created = await store.addDish(
        name: _nameCtrl.text,
        price: price,
        category: category,
        isVeg: _isVeg,
        stockLeft: stock,
        maxStock: maxStock,
        unit: _unitCtrl.text,
        imageUrl: _imageUrlCtrl.text,
        shortCode: _shortCodeCtrl.text.trim(),
        isFavorite: _isFavorite,
        variants: _variants,
        addons: _addons,
        recipe: _recipe,
      );
      ok = created != null;
    } else {
      ok = await store.updateDish(
        productId: widget.existing!.id,
        name: _nameCtrl.text,
        price: price,
        category: category,
        isVeg: _isVeg,
        stockLeft: stock,
        maxStock: maxStock,
        unit: _unitCtrl.text,
        imageUrl: _imageUrlCtrl.text,
        shortCode: _shortCodeCtrl.text.trim(),
        isFavorite: _isFavorite,
        variants: _variants,
        addons: _addons,
        recipe: _recipe,
      );
    }

    if (!mounted) return;
    setState(() => _saving = false);

    if (ok) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF0F172A),
          content: Text(
            widget.existing == null
                ? 'Added "${_nameCtrl.text.trim()}" to the menu.'
                : 'Updated "${_nameCtrl.text.trim()}" (₹${price.toStringAsFixed(0)}).',
            style: const TextStyle(color: Colors.white),
          ),
        ),
      );
    } else if (store.lastSyncError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: Color(0xFF1E40AF),
          content: Text(store.lastSyncError!),
        ),
      );
    }
  }

  Future<void> _confirmDelete() async {
    final p = widget.existing;
    if (p == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Dish'),
        content: Text('Delete "${p.name}" from Deyvee Hotel Restaurant menu?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Color(0xFF1E40AF),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;
    final ok = await context.read<POSStore>().deleteDish(p.id);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF0F172A),
          content: Text(
            'Removed "${p.name}" from menu.',
            style: const TextStyle(color: Colors.white),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<POSStore>();
    final categories =
        store.restaurantCategories.where((c) => c != 'All').toList();
    final isEditing = widget.existing != null;
    final previewProduct = Product(
      id: widget.existing?.id ?? 'D-NEW',
      name: _nameCtrl.text,
      price: 0,
      category: _selectedCategory,
      stockLeft: 1,
      maxStock: 1,
      imageUrl: _imageUrlCtrl.text.trim().isEmpty
          ? null
          : _imageUrlCtrl.text.trim(),
    );

    return AlertDialog(
      backgroundColor: Theme.of(context).colorScheme.surface,
      title: Row(
        children: [
          Icon(
            isEditing ? Icons.edit_note : Icons.add_circle_outline,
            color: const Color(0xFF1E40AF),
          ),
          const SizedBox(width: 10),
          Text(isEditing ? 'Edit Dish, Price & Picture' : 'Add New Menu Dish'),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Live Dish Picture Preview + Upload Controls
                Row(
                  children: [
                    Container(
                      width: 96,
                      height: 76,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF2E3440)),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(9),
                        child: DishImage(product: previewProduct, iconSize: 28),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Dish Picture',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  foregroundColor: const Color(0xFF1E40AF),
                                  side: const BorderSide(
                                      color: Color(0xFF1E40AF)),
                                ),
                                onPressed: _pickFromGallery,
                                icon: const Icon(Icons.photo_library_outlined,
                                    size: 16),
                                label: const Text('Dish Gallery'),
                              ),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  foregroundColor: const Color(0xFF475569),
                                  side: const BorderSide(
                                      color: Color(0xFFE2E8F0)),
                                ),
                                onPressed: _uploadToPcDisk,
                                icon: const Icon(Icons.save_alt, size: 16),
                                label: const Text('Save to PC Disk'),
                              ),
                              if (_imageUrlCtrl.text.isNotEmpty)
                                TextButton.icon(
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    foregroundColor: Color(0xFF1E40AF),
                                  ),
                                  onPressed: () =>
                                      setState(() => _imageUrlCtrl.clear()),
                                  icon: const Icon(Icons.close, size: 15),
                                  label: const Text('Clear'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _imageUrlCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Asset Path, PC File (/dish_images/...), or URL',
                    hintText: 'assets/images/25.jpg or https://...',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) {
                    if (v != null && v.trim().startsWith('data:image')) {
                      return 'Base64 images are disabled. Use Dish Gallery, PC Disk, or URL.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Dish Name *',
                    hintText: 'e.g. Malabar Prawn Roast',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Enter dish name' : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    SizedBox(
                      width: 150,
                      child: TextFormField(
                        controller: _shortCodeCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Short Code',
                          hintText: 'e.g. 101',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SwitchListTile(
                        value: _isFavorite,
                        onChanged: (v) => setState(() => _isFavorite = v),
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: const Text('Favorite Dish',
                            style: TextStyle(fontSize: 13)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _priceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Price (₹) *',
                          prefixText: '₹ ',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          final parsed = double.tryParse((v ?? '').trim());
                          if (parsed == null || parsed <= 0) {
                            return 'Price must be > ₹0';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(
                            value: true,
                            icon: Icon(Icons.circle,
                                size: 10, color: Colors.green),
                            label: Text('Veg'),
                          ),
                          ButtonSegment(
                            value: false,
                            icon: Icon(Icons.circle,
                                size: 10, color: Color(0xFF1E40AF)),
                            label: Text('Non-Veg'),
                          ),
                        ],
                        selected: {_isVeg},
                        onSelectionChanged: (s) =>
                            setState(() => _isVeg = s.first),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _addingNewCategory
                          ? TextFormField(
                              controller: _customCategoryCtrl,
                              decoration: const InputDecoration(
                                labelText: 'New Category Name *',
                                hintText: 'e.g. Seafood Specials',
                                border: OutlineInputBorder(),
                              ),
                              validator: (v) => (_addingNewCategory &&
                                      (v == null || v.trim().isEmpty))
                                  ? 'Enter category'
                                  : null,
                            )
                          : DropdownButtonFormField<String>(
                              initialValue:
                                  categories.contains(_selectedCategory)
                                      ? _selectedCategory
                                      : categories.first,
                              decoration: const InputDecoration(
                                labelText: 'Category',
                                border: OutlineInputBorder(),
                              ),
                              items: categories
                                  .map((c) => DropdownMenuItem(
                                      value: c, child: Text(c)))
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _selectedCategory = v);
                                }
                              },
                            ),
                    ),
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: () => setState(
                          () => _addingNewCategory = !_addingNewCategory),
                      icon: Icon(
                          _addingNewCategory ? Icons.list : Icons.add,
                          size: 18),
                      label: Text(_addingNewCategory ? 'Existing' : 'New Cat'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _stockCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Current Stock',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          final n = int.tryParse((v ?? '').trim());
                          if (n == null || n < 0) return 'Valid number';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _maxStockCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Max Capacity',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          final n = int.tryParse((v ?? '').trim());
                          if (n == null || n <= 0) return 'Valid > 0';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 90,
                      child: TextFormField(
                        controller: _unitCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Unit',
                          hintText: 'pcs',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    'Portion Variants (${_variants.length})',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  children: [
                    if (_variants.isNotEmpty)
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _variants
                            .map((v) => Chip(
                                  label: Text(
                                      '${v.name} (₹${v.price.toStringAsFixed(0)})',
                                      style: const TextStyle(fontSize: 11)),
                                  onDeleted: () =>
                                      setState(() => _variants.remove(v)),
                                ))
                            .toList(),
                      ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _variantNameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Variant (e.g. Half)',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 90,
                          child: TextField(
                            controller: _variantPriceCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Price ₹',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.add_circle,
                              color: Color(0xFF1E40AF)),
                          onPressed: () {
                            final n = _variantNameCtrl.text.trim();
                            final pr = double.tryParse(
                                _variantPriceCtrl.text.trim());
                            if (n.isEmpty || pr == null || pr < 0) return;
                            setState(() {
                              _variants
                                  .add(ProductVariant(name: n, price: pr));
                              _variantNameCtrl.clear();
                              _variantPriceCtrl.clear();
                            });
                          },
                        ),
                      ],
                    ),
                  ],
                ),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    'Add-ons (${_addons.length})',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  children: [
                    if (_addons.isNotEmpty)
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _addons
                            .map((a) => Chip(
                                  label: Text(
                                      '${a.name} (+₹${a.price.toStringAsFixed(0)})',
                                      style: const TextStyle(fontSize: 11)),
                                  onDeleted: () =>
                                      setState(() => _addons.remove(a)),
                                ))
                            .toList(),
                      ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _addonNameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Add-on (e.g. Extra Cheese)',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 90,
                          child: TextField(
                            controller: _addonPriceCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: '+Price ₹',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.add_circle,
                              color: Color(0xFF1E40AF)),
                          onPressed: () {
                            final n = _addonNameCtrl.text.trim();
                            final pr =
                                double.tryParse(_addonPriceCtrl.text.trim());
                            if (n.isEmpty || pr == null || pr < 0) return;
                            setState(() {
                              _addons.add(ProductAddon(name: n, price: pr));
                              _addonNameCtrl.clear();
                              _addonPriceCtrl.clear();
                            });
                          },
                        ),
                      ],
                    ),
                  ],
                ),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    'Recipe Raw Materials (${_recipe.length})',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  children: [
                    if (_recipe.isNotEmpty)
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _recipe.map((r) {
                          final ing = store.rawIngredients
                              .where((i) => i.id == r.ingredientId)
                              .firstOrNull;
                          final label = ing != null
                              ? '${ing.name} (${r.quantityPerServing} ${ing.unit})'
                              : '${r.ingredientId} (${r.quantityPerServing})';
                          return Chip(
                            label: Text(label,
                                style: const TextStyle(fontSize: 11)),
                            onDeleted: () =>
                                setState(() => _recipe.remove(r)),
                          );
                        }).toList(),
                      ),
                    if (store.rawIngredients.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: store.rawIngredients
                                      .any((i) => i.id == _selectedRecipeIngId)
                                  ? _selectedRecipeIngId
                                  : store.rawIngredients.first.id,
                              decoration: const InputDecoration(
                                labelText: 'Ingredient',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              items: store.rawIngredients
                                  .map((i) => DropdownMenuItem(
                                        value: i.id,
                                        child: Text('${i.name} (${i.unit})'),
                                      ))
                                  .toList(),
                              onChanged: (v) =>
                                  setState(() => _selectedRecipeIngId = v),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 85,
                            child: TextField(
                              controller: _recipeQtyCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Qty/svg',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.add_circle,
                                color: Color(0xFF1E40AF)),
                            onPressed: () {
                              final ingId = _selectedRecipeIngId ??
                                  store.rawIngredients.first.id;
                              final q =
                                  double.tryParse(_recipeQtyCtrl.text.trim());
                              if (q == null || q <= 0) return;
                              setState(() {
                                _recipe.removeWhere(
                                    (r) => r.ingredientId == ingId);
                                _recipe.add(RecipeIngredientUsage(
                                  ingredientId: ingId,
                                  quantityPerServing: q,
                                ));
                              });
                            },
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        if (isEditing)
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: Color(0xFF1E40AF)),
            onPressed: _saving ? null : _confirmDelete,
            icon: const Icon(Icons.delete_outline, size: 18),
            label: const Text('Delete'),
          ),
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF1E40AF),
            foregroundColor: Colors.white,
          ),
          onPressed: _saving ? null : _save,
          child: Text(
            isEditing ? 'Save Changes' : 'Add Dish',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }
}

class ManageTablesAndCategoriesDialog extends StatefulWidget {
  const ManageTablesAndCategoriesDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      builder: (_) => const ManageTablesAndCategoriesDialog(),
    );
  }

  @override
  State<ManageTablesAndCategoriesDialog> createState() =>
      _ManageTablesAndCategoriesDialogState();
}

class _ManageTablesAndCategoriesDialogState
    extends State<ManageTablesAndCategoriesDialog> {
  final _tableCtrl = TextEditingController();
  final _categoryCtrl = TextEditingController();
  String _selectedArea = 'Main Hall';

  @override
  void dispose() {
    _tableCtrl.dispose();
    _categoryCtrl.dispose();
    super.dispose();
  }

  Future<void> _addTable() async {
    final name = _tableCtrl.text.trim();
    if (name.isEmpty) return;
    final ok = await context.read<POSStore>().addTable(
          name,
          area: _selectedArea,
        );
    if (!mounted) return;
    if (ok) {
      _tableCtrl.clear();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: Color(0xFFB45309),
          content: Text('Table already exists or invalid name.'),
        ),
      );
    }
  }

  Future<void> _renameTablePrompt(String oldName) async {
    final ctrl = TextEditingController(text: oldName);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Edit Table "$oldName"'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'New Table Number / Name',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (newName != null && newName.isNotEmpty && mounted) {
      await context.read<POSStore>().renameTable(oldName, newName);
    }
  }

  Future<void> _addCategory() async {
    final name = _categoryCtrl.text.trim();
    if (name.isEmpty) return;
    final ok = await context.read<POSStore>().addCategory(name);
    if (!mounted) return;
    if (ok) {
      _categoryCtrl.clear();
    }
  }

  Future<void> _renameCategoryPrompt(String oldName) async {
    final ctrl = TextEditingController(text: oldName);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Rename Category "$oldName"'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'New Category Name',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (newName != null && newName.isNotEmpty && mounted) {
      await context.read<POSStore>().renameCategory(oldName, newName);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<POSStore>();
    final categories =
        store.restaurantCategories.where((c) => c != 'All').toList();

    return AlertDialog(
      backgroundColor: Theme.of(context).colorScheme.surface,
      title: const Row(
        children: [
          Icon(Icons.table_restaurant, color: Color(0xFF1E40AF)),
          SizedBox(width: 10),
          Text('Manage Tables & Categories'),
        ],
      ),
      content: SizedBox(
        width: 540,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Dining Tables & Takeaway Counters (Add, Edit, Delete)',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _tableCtrl,
                      onSubmitted: (_) => _addTable(),
                      decoration: const InputDecoration(
                        labelText: 'New Table / Counter Name',
                        hintText: 'e.g. Table 11, VIP Hall 1, Takeaway 3',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _selectedArea,
                      isDense: true,
                      decoration: const InputDecoration(
                        labelText: 'Zone / Area',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        'Main Hall',
                        'AC Hall',
                        'Garden',
                        'VIP Hall',
                        'Takeaway',
                      ]
                          .map((a) => DropdownMenuItem(
                              value: a,
                              child: Text(a, overflow: TextOverflow.ellipsis)))
                          .toList(),
                      onChanged: (v) =>
                          setState(() => _selectedArea = v ?? 'Main Hall'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1E40AF),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 14),
                    ),
                    onPressed: _addTable,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add Table',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: store.restaurantTables.map((t) {
                  final area = store.areaForTable(t);
                  return Semantics(
                    label: 'Table option $t',
                    child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color:
                          Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFF2E3440)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('$t ($area)', style: const TextStyle(fontSize: 12.5)),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () => _renameTablePrompt(t),
                          child: Semantics(
                            button: true,
                            label: 'Edit $t',
                            child: const Tooltip(
                              message: 'Edit table',
                              child: Icon(Icons.edit,
                                  size: 14, color: Color(0xFFB45309)),
                            ),
                          ),
                        ),
                        if (store.restaurantTables.length > 1) ...[
                          const SizedBox(width: 6),
                          InkWell(
                            onTap: () => store.removeTable(t),
                            child: Semantics(
                              button: true,
                              label: 'Remove $t',
                              child: const Tooltip(
                                message: 'Remove table',
                                child: Icon(Icons.close,
                                    size: 14, color: Color(0xFF1E40AF)),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    ),
                  );
                }).toList(),
              ),
              const Divider(height: 28, color: Color(0xFFE2E8F0)),
              const Text(
                'Menu Categories (Add, Rename, Delete)',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _categoryCtrl,
                      onSubmitted: (_) => _addCategory(),
                      decoration: const InputDecoration(
                        labelText: 'New Category Name',
                        hintText: 'e.g. South Indian, Combos, Seafood',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF1E40AF),
                      side: const BorderSide(color: Color(0xFF1E40AF)),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 14),
                    ),
                    onPressed: _addCategory,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add Category'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: categories.map((c) {
                  return Semantics(
                    label: 'Category option $c',
                    child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color:
                          Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFF2E3440)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(c, style: const TextStyle(fontSize: 12)),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () => _renameCategoryPrompt(c),
                          child: Semantics(
                            button: true,
                            label: 'Rename $c',
                            child: const Tooltip(
                              message: 'Rename category',
                              child: Icon(Icons.edit,
                                  size: 14, color: Color(0xFFB45309)),
                            ),
                          ),
                        ),
                        if (categories.length > 1) ...[
                          const SizedBox(width: 6),
                          InkWell(
                            onTap: () => store.deleteCategory(c),
                            child: Semantics(
                              button: true,
                              label: 'Remove $c',
                              child: const Tooltip(
                                message: 'Remove category',
                                child: Icon(Icons.close,
                                    size: 14, color: Color(0xFF1E40AF)),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

class AdminExpenseDialog extends StatefulWidget {
  final DailyExpenseItem? existing;

  const AdminExpenseDialog({super.key, this.existing});

  static Future<void> show(BuildContext context, {DailyExpenseItem? existing}) {
    return showDialog(
      context: context,
      builder: (_) => AdminExpenseDialog(existing: existing),
    );
  }

  @override
  State<AdminExpenseDialog> createState() => _AdminExpenseDialogState();
}

class _AdminExpenseDialogState extends State<AdminExpenseDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _voucherCtrl;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _amountCtrl;

  @override
  void initState() {
    super.initState();
    _voucherCtrl =
        TextEditingController(text: widget.existing?.voucherNo ?? '');
    _titleCtrl = TextEditingController(text: widget.existing?.title ?? '');
    _amountCtrl = TextEditingController(
      text: widget.existing != null
          ? widget.existing!.amount.toStringAsFixed(0)
          : '',
    );
  }

  @override
  void dispose() {
    _voucherCtrl.dispose();
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final store = context.read<POSStore>();
    final amt = double.parse(_amountCtrl.text.trim());
    if (widget.existing == null) {
      await store.addExpense(
        title: _titleCtrl.text,
        voucherNo: _voucherCtrl.text,
        amount: amt,
      );
    } else {
      await store.updateExpense(
        expenseId: widget.existing!.id,
        title: _titleCtrl.text,
        voucherNo: _voucherCtrl.text,
        amount: amt,
      );
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return AlertDialog(
      backgroundColor: Theme.of(context).colorScheme.surface,
      title: Text(isEdit ? 'Edit Expense Voucher' : 'Add Expense Voucher'),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _voucherCtrl,
                decoration: const InputDecoration(
                  labelText: 'Voucher No *',
                  hintText: 'e.g. V No 106',
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Expense Description *',
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _amountCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Amount (₹) *',
                  prefixText: '₹ ',
                  border: OutlineInputBorder(),
                ),
                validator: (v) {
                  final n = double.tryParse((v ?? '').trim());
                  return (n == null || n <= 0) ? 'Valid amount > 0' : null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _save,
          child: Text(isEdit ? 'Save' : 'Add Expense'),
        ),
      ],
    );
  }
}

class AdminStaffDialog extends StatefulWidget {
  final AppUser? existing;

  const AdminStaffDialog({super.key, this.existing});

  static Future<void> show(BuildContext context, {AppUser? existing}) {
    return showDialog(
      context: context,
      builder: (_) => AdminStaffDialog(existing: existing),
    );
  }

  @override
  State<AdminStaffDialog> createState() => _AdminStaffDialogState();
}

class _AdminStaffDialogState extends State<AdminStaffDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _usernameCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _passwordCtrl;
  late UserRole _role;
  late List<String> _allowedAreas;
  bool _obscurePassword = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _usernameCtrl =
        TextEditingController(text: widget.existing?.username ?? '');
    _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
    _emailCtrl = TextEditingController(text: widget.existing?.email ?? '');
    _passwordCtrl = TextEditingController();
    _role = widget.existing?.role ?? UserRole.waiter;
    _allowedAreas = List<String>.from(widget.existing?.allowedAreas ?? []);
  }

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final store = context.read<POSStore>();
    bool ok;
    if (widget.existing == null) {
      ok = await store.addStaff(
        username: _usernameCtrl.text,
        name: _nameCtrl.text,
        email: _emailCtrl.text,
        role: _role,
        password: _passwordCtrl.text,
        allowedAreas: _allowedAreas,
      );
    } else {
      ok = await store.updateStaff(
        userId: widget.existing!.id,
        username: _usernameCtrl.text,
        name: _nameCtrl.text,
        email: _emailCtrl.text,
        role: _role,
        password: _passwordCtrl.text,
        allowedAreas: _allowedAreas,
      );
    }
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() => _error = 'User ID already in use or invalid role update.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    final roles = UserRole.values.where((r) => !r.isHidden).toList();

    return AlertDialog(
      backgroundColor: Theme.of(context).colorScheme.surface,
      title: Text(isEdit ? 'Edit Staff Account' : 'Add Staff Account'),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _usernameCtrl,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'User ID *',
                    hintText: 'e.g. waiter3, chef_raj',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) {
                    final clean = (v ?? '').trim().toLowerCase();
                    if (!RegExp(r'^[a-z0-9._-]{3,32}$').hasMatch(clean)) {
                      return 'Use 3–32 chars (a-z, 0-9, ., _, -)';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Staff Name *',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _emailCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Email (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<UserRole>(
                  initialValue: roles.contains(_role) ? _role : UserRole.waiter,
                  decoration: const InputDecoration(
                    labelText: 'Section / Role',
                    border: OutlineInputBorder(),
                  ),
                  items: roles
                      .map((r) =>
                          DropdownMenuItem(value: r, child: Text(r.label)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _role = v);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _passwordCtrl,
                  obscureText: _obscurePassword,
                  maxLength: 64,
                  decoration: InputDecoration(
                    labelText: isEdit
                        ? 'New Password (leave blank to keep current)'
                        : 'Login Password *',
                    counterText: '',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(_obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined),
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                    ),
                  ),
                  validator: (v) {
                    final clean = v?.trim() ?? '';
                    if (isEdit && clean.isEmpty) return null;
                    if (clean.length < 4 || clean.length > 64) {
                      return 'Enter 4–64 characters';
                    }
                    return null;
                  },
                ),
                if (_role == UserRole.waiter) ...[
                  const SizedBox(height: 12),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Allowed Table Zones (empty = all areas)',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: context.watch<POSStore>().tableZones.map((zone) {
                      final selected = _allowedAreas.contains(zone);
                      return FilterChip(
                        label: Text(zone, style: const TextStyle(fontSize: 11.5)),
                        selected: selected,
                        onSelected: (v) {
                          setState(() {
                            if (v) {
                              _allowedAreas.add(zone);
                            } else {
                              _allowedAreas.remove(zone);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(_error!, style: const TextStyle(color: Color(0xFFB91C1C))),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _save,
          child: Text(isEdit ? 'Save' : 'Add Staff'),
        ),
      ],
    );
  }
}
