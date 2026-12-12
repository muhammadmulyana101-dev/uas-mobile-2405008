import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ====== UBAH BAGIAN INI AGAR TEMA APLIKASI ANDA UNIK ======
const appName = 'Kopi Nusantara';
const appTagline = 'Katalog kopi lokal Indonesia';
const categories = ['Arabika', 'Robusta', 'Liberika', 'Blend'];
const primary = Color(0xFF6F4E37);
// ===========================================================

final tabIndex = ValueNotifier<int>(0);
final refresh = ValueNotifier<int>(0);

// ---------------- MODEL ----------------
class Item {
  String id, name, category, description, imagePath;
  int price;
  Item({
    required this.id,
    required this.name,
    required this.category,
    required this.price,
    required this.description,
    this.imagePath = '',
  });
  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'category': category,
        'price': price,
        'description': description,
        'imagePath': imagePath,
      };
  factory Item.fromMap(Map<String, dynamic> m) => Item(
        id: m['id'],
        name: m['name'],
        category: m['category'],
        price: m['price'],
        description: m['description'],
        imagePath: m['imagePath'] ?? '',
      );
}

// ---------------- PENYIMPANAN LOKAL ----------------
class Store {
  static Future<List<Map<String, dynamic>>> _list(String k) async {
    final p = await SharedPreferences.getInstance();
    final s = p.getString(k);
    if (s == null) return [];
    return List<Map<String, dynamic>>.from(jsonDecode(s));
  }

  static Future<void> _save(String k, List<Map<String, dynamic>> v) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(k, jsonEncode(v));
  }

  // --- user ---
  static Future<String?> register(
      String name, String nim, String email, String pass) async {
    final users = await _list('users');
    if (users.any((u) => u['email'] == email)) return 'Email sudah terdaftar';
    users.add({'name': name, 'nim': nim, 'email': email, 'pass': pass});
    await _save('users', users);
    return null;
  }

  static Future<bool> login(String email, String pass) async {
    final users = await _list('users');
    final ok = users.any((u) => u['email'] == email && u['pass'] == pass);
    if (ok) {
      final p = await SharedPreferences.getInstance();
      await p.setString('session', email);
    }
    return ok;
  }

  static Future<Map<String, dynamic>?> currentUser() async {
    final p = await SharedPreferences.getInstance();
    final email = p.getString('session');
    if (email == null) return null;
    final users = await _list('users');
    for (final u in users) {
      if (u['email'] == email) return u;
    }
    return null;
  }

  static Future<void> updateName(String name) async {
    final p = await SharedPreferences.getInstance();
    final email = p.getString('session');
    final users = await _list('users');
    for (final u in users) {
      if (u['email'] == email) u['name'] = name;
    }
    await _save('users', users);
  }

  static Future<void> logout() async {
    final p = await SharedPreferences.getInstance();
    await p.remove('session');
  }

  // --- item (CRUD) ---
  static Future<List<Item>> items() async =>
      (await _list('items')).map((m) => Item.fromMap(m)).toList();

  static Future<void> saveItem(Item item) async {
    final list = await _list('items');
    final i = list.indexWhere((m) => m['id'] == item.id);
    if (i >= 0) {
      list[i] = item.toMap();
    } else {
      list.add(item.toMap());
    }
    await _save('items', list);
  }

  static Future<void> deleteItem(String id) async {
    final list = await _list('items');
    list.removeWhere((m) => m['id'] == id);
    await _save('items', list);
  }

  static Future<Item?> getItem(String id) async {
    for (final i in await items()) {
      if (i.id == id) return i;
    }
    return null;
  }
}

// ---------------- UTIL ----------------
String rupiah(int v) {
  final s = v.toString();
  final b = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return 'Rp $b';
}

void snack(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

Widget itemImage(String path, {double? h}) {
  if (path.isNotEmpty && File(path).existsSync()) {
    return Image.file(File(path),
        height: h, width: double.infinity, fit: BoxFit.cover);
  }
  return Container(
    height: h,
    width: double.infinity,
    color: primary.withOpacity(0.12),
    child: Icon(Icons.coffee, size: (h ?? 80) / 2.5, color: primary),
  );
}

BottomNavigationBar navBar(BuildContext c, int cur, ValueChanged<int> onTap) =>
    BottomNavigationBar(
      currentIndex: cur,
      onTap: onTap,
      items: const [
        BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Beranda'),
        BottomNavigationBarItem(
            icon: Icon(Icons.add_circle_outline), label: 'Tambah'),
        BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Profil'),
      ],
    );

// bottom nav untuk halaman yang di-push (Detail, Edit)
BottomNavigationBar pushedNav(BuildContext c) => navBar(c, 0, (i) {
      tabIndex.value = i;
      Navigator.of(c).popUntil((r) => r.isFirst);
    });

// ---------------- MAIN ----------------
void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: appName,
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: primary),
          useMaterial3: true,
          inputDecorationTheme: const InputDecorationTheme(
              border: OutlineInputBorder(), isDense: true),
        ),
        home: const Gate(),
      );
}

class Gate extends StatelessWidget {
  const Gate({super.key});
  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: Store.currentUser(),
        builder: (c, s) {
          if (s.connectionState != ConnectionState.done) {
            return const Scaffold(
                body: Center(child: CircularProgressIndicator()));
          }
          return s.data == null ? const LoginPage() : const MainShell();
        },
      );
}

// ---------------- 1. LOGIN ----------------
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController(), pass = TextEditingController();
  bool hide = true;

  Future<void> _login() async {
    if (email.text.trim().isEmpty || pass.text.isEmpty) {
      snack(context, 'Email dan kata sandi wajib diisi');
      return;
    }
    final ok = await Store.login(email.text.trim(), pass.text);
    if (!mounted) return;
    if (ok) {
      tabIndex.value = 0;
      Navigator.pushReplacement(
          context, MaterialPageRoute(builder: (_) => const MainShell()));
    } else {
      snack(context, 'Email atau kata sandi salah');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(children: [
                const Icon(Icons.coffee, size: 72, color: primary),
                const SizedBox(height: 12),
                const Text('Selamat Datang',
                    style:
                        TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                Text(appTagline),
                const SizedBox(height: 32),
                TextField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Email')),
                const SizedBox(height: 12),
                TextField(
                  controller: pass,
                  obscureText: hide,
                  decoration: InputDecoration(
                    labelText: 'Kata sandi',
                    suffixIcon: IconButton(
                        icon: Icon(
                            hide ? Icons.visibility : Icons.visibility_off),
                        onPressed: () => setState(() => hide = !hide)),
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                        onPressed: _login, child: const Text('Masuk'))),
                TextButton(
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const RegisterPage())),
                  child: const Text('Belum terdaftar? Buat akun'),
                ),
              ]),
            ),
          ),
        ),
      );
}

// ---------------- 2. DAFTAR AKUN ----------------
class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});
  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final key = GlobalKey<FormState>();
  final name = TextEditingController(),
      nim = TextEditingController(),
      email = TextEditingController(),
      pass = TextEditingController(),
      pass2 = TextEditingController();

  String? req(String? v) => (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null;

  Future<void> _register() async {
    if (!key.currentState!.validate()) return;
    final err = await Store.register(
        name.text.trim(), nim.text.trim(), email.text.trim(), pass.text);
    if (!mounted) return;
    if (err != null) {
      snack(context, err);
    } else {
      snack(context, 'Akun berhasil dibuat, silakan masuk');
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: const Text('Registrasi'),
            backgroundColor: Theme.of(context).colorScheme.inversePrimary),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: key,
            child: Column(children: [
              TextFormField(
                  controller: name,
                  validator: req,
                  decoration: const InputDecoration(labelText: 'Nama lengkap')),
              const SizedBox(height: 12),
              TextFormField(
                  controller: nim,
                  validator: req,
                  decoration: const InputDecoration(labelText: 'NIM')),
              const SizedBox(height: 12),
              TextFormField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) => (v == null || !v.contains('@'))
                      ? 'Email tidak valid'
                      : null,
                  decoration: const InputDecoration(labelText: 'Email')),
              const SizedBox(height: 12),
              TextFormField(
                  controller: pass,
                  obscureText: true,
                  validator: (v) => (v == null || v.length < 6)
                      ? 'Minimal 6 karakter'
                      : null,
                  decoration: const InputDecoration(labelText: 'Kata sandi')),
              const SizedBox(height: 12),
              TextFormField(
                  controller: pass2,
                  obscureText: true,
                  validator: (v) =>
                      v != pass.text ? 'Kata sandi tidak sama' : null,
                  decoration:
                      const InputDecoration(labelText: 'Ulangi kata sandi')),
              const SizedBox(height: 20),
              SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                      onPressed: _register, child: const Text('Buat Akun'))),
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Sudah terdaftar? Masuk')),
            ]),
          ),
        ),
      );
}

// ---------------- SHELL (bottom nav) ----------------
class MainShell extends StatelessWidget {
  const MainShell({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: tabIndex,
        builder: (c, i, _) => Scaffold(
          body: IndexedStack(index: i, children: [
            const HomePage(),
            FormPage(onSaved: () {
              refresh.value++;
              tabIndex.value = 0;
            }),
            const ProfilePage(),
          ]),
          bottomNavigationBar: navBar(c, i, (v) => tabIndex.value = v),
        ),
      );
}

// ---------------- 3. BERANDA / KATALOG ----------------
class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String q = '', cat = 'Semua';

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Katalog Data'),
          backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        ),
        body: ValueListenableBuilder<int>(
          valueListenable: refresh,
          builder: (c, _, __) => FutureBuilder<List<Item>>(
            future: Store.items(),
            builder: (c, s) {
              if (!s.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final list = s.data!
                  .where((e) =>
                      (cat == 'Semua' || e.category == cat) &&
                      e.name.toLowerCase().contains(q.toLowerCase()))
                  .toList();
              return Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                  child: TextField(
                    decoration: const InputDecoration(
                        hintText: 'Cari item...',
                        prefixIcon: Icon(Icons.search)),
                    onChanged: (v) => setState(() => q = v),
                  ),
                ),
                SizedBox(
                  height: 48,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    children: ['Semua', ...categories]
                        .map((k) => Padding(
                              padding: const EdgeInsets.all(4),
                              child: ChoiceChip(
                                  label: Text(k),
                                  selected: cat == k,
                                  onSelected: (_) => setState(() => cat = k)),
                            ))
                        .toList(),
                  ),
                ),
                Expanded(
                  child: list.isEmpty
                      ? const Center(
                          child: Text('Belum ada data.\nTekan "Tambah" untuk menambah.',
                              textAlign: TextAlign.center))
                      : GridView.builder(
                          padding: const EdgeInsets.all(12),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  mainAxisSpacing: 12,
                                  crossAxisSpacing: 12,
                                  childAspectRatio: 0.8),
                          itemCount: list.length,
                          itemBuilder: (c, i) {
                            final it = list[i];
                            return InkWell(
                              onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => DetailPage(id: it.id))),
                              child: Card(
                                clipBehavior: Clip.antiAlias,
                                child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                          child: itemImage(it.imagePath)),
                                      Padding(
                                        padding: const EdgeInsets.all(8),
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(it.name,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold)),
                                              Text(it.category,
                                                  style: const TextStyle(
                                                      fontSize: 12)),
                                              Text(rupiah(it.price),
                                                  style: const TextStyle(
                                                      color: primary)),
                                            ]),
                                      ),
                                    ]),
                              ),
                            );
                          },
                        ),
                ),
              ]);
            },
          ),
        ),
      );
}

// ---------------- 4. DETAIL ----------------
class DetailPage extends StatefulWidget {
  final String id;
  const DetailPage({super.key, required this.id});
  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  Item? item;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final i = await Store.getItem(widget.id);
    if (mounted) setState(() => item = i);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Hapus data?'),
        content: Text('"${item!.name}" akan dihapus permanen.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Batal')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Hapus')),
        ],
      ),
    );
    if (ok == true) {
      await Store.deleteItem(item!.id);
      refresh.value++;
      if (mounted) {
        snack(context, 'Data dihapus');
        Navigator.pop(context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final it = item;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detail'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: it == null
            ? null
            : [
                IconButton(
                  icon: const Icon(Icons.edit),
                  onPressed: () async {
                    final r = await Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => FormPage(item: it)));
                    if (r == true) _load();
                  },
                ),
                IconButton(icon: const Icon(Icons.delete), onPressed: _delete),
              ],
      ),
      body: it == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(children: [
              itemImage(it.imagePath, h: 260),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(it.name,
                          style: const TextStyle(
                              fontSize: 22, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Chip(label: Text(it.category)),
                            Text(rupiah(it.price),
                                style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: primary)),
                          ]),
                      const SizedBox(height: 12),
                      const Text('Deskripsi',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(it.description),
                    ]),
              ),
            ]),
      bottomNavigationBar: pushedNav(context),
    );
  }
}

// ---------------- 5. TAMBAH / EDIT ----------------
class FormPage extends StatefulWidget {
  final Item? item; // null = tambah
  final VoidCallback? onSaved; // dipakai saat mode tab "Tambah"
  const FormPage({super.key, this.item, this.onSaved});
  @override
  State<FormPage> createState() => _FormPageState();
}

class _FormPageState extends State<FormPage> {
  final key = GlobalKey<FormState>();
  final name = TextEditingController(),
      price = TextEditingController(),
      desc = TextEditingController();
  String category = categories.first;
  String imagePath = '';

  bool get editing => widget.item != null;

  @override
  void initState() {
    super.initState();
    final i = widget.item;
    if (i != null) {
      name.text = i.name;
      price.text = i.price.toString();
      desc.text = i.description;
      category = i.category;
      imagePath = i.imagePath;
    }
  }

  Future<void> _pick() async {
    final x = await ImagePicker()
        .pickImage(source: ImageSource.gallery, maxWidth: 900);
    if (x == null) return;
    final dir = await getApplicationDocumentsDirectory();
    final saved = await File(x.path)
        .copy('${dir.path}/${DateTime.now().millisecondsSinceEpoch}.jpg');
    setState(() => imagePath = saved.path);
  }

  Future<void> _save() async {
    if (!key.currentState!.validate()) return;
    final it = Item(
      id: widget.item?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      name: name.text.trim(),
      category: category,
      price: int.parse(price.text.trim()),
      description: desc.text.trim(),
      imagePath: imagePath,
    );
    await Store.saveItem(it);
    refresh.value++;
    if (!mounted) return;
    snack(context, editing ? 'Data diperbarui' : 'Data ditambahkan');
    if (editing) {
      Navigator.pop(context, true);
    } else {
      name.clear();
      price.clear();
      desc.clear();
      setState(() {
        imagePath = '';
        category = categories.first;
      });
      widget.onSaved?.call();
    }
  }

  String? req(String? v) => (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(editing ? 'Edit Data' : 'Formulir Input'),
          backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: key,
            child: Column(children: [
              InkWell(
                onTap: _pick,
                child: Container(
                  height: 160,
                  width: double.infinity,
                  decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey),
                      borderRadius: BorderRadius.circular(8)),
                  clipBehavior: Clip.antiAlias,
                  child: imagePath.isNotEmpty && File(imagePath).existsSync()
                      ? Image.file(File(imagePath), fit: BoxFit.cover)
                      : const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                              Icon(Icons.add_a_photo, size: 36),
                              SizedBox(height: 6),
                              Text('Unggah foto item'),
                            ]),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                  controller: name,
                  validator: req,
                  decoration: const InputDecoration(labelText: 'Nama item')),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: category,
                decoration: const InputDecoration(labelText: 'Kategori'),
                items: categories
                    .map((k) => DropdownMenuItem(value: k, child: Text(k)))
                    .toList(),
                onChanged: (v) => setState(() => category = v!),
              ),
              const SizedBox(height: 12),
              TextFormField(
                  controller: price,
                  keyboardType: TextInputType.number,
                  validator: (v) => int.tryParse(v ?? '') == null
                      ? 'Masukkan angka'
                      : null,
                  decoration: const InputDecoration(
                      labelText: 'Harga', prefixText: 'Rp ')),
              const SizedBox(height: 12),
              TextFormField(
                  controller: desc,
                  validator: req,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Deskripsi')),
              const SizedBox(height: 20),
              SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                      onPressed: _save,
                      child: Text(editing ? 'Simpan Perubahan' : 'Simpan'))),
            ]),
          ),
        ),
        bottomNavigationBar: editing ? pushedNav(context) : null,
      );
}

// ---------------- 6. PROFIL ----------------
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  Map<String, dynamic>? user;

  @override
  void initState() {
    super.initState();
    _load();
    tabIndex.addListener(_onTab);
  }

  @override
  void dispose() {
    tabIndex.removeListener(_onTab);
    super.dispose();
  }

  void _onTab() {
    if (tabIndex.value == 2) _load();
  }

  Future<void> _load() async {
    final u = await Store.currentUser();
    if (mounted) setState(() => user = u);
  }

  Future<void> _editName() async {
    final c = TextEditingController(text: user?['name'] ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ubah Profil'),
        content: TextField(
            controller: c,
            decoration: const InputDecoration(labelText: 'Nama lengkap')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Simpan')),
        ],
      ),
    );
    if (ok == true && c.text.trim().isNotEmpty) {
      await Store.updateName(c.text.trim());
      _load();
    }
  }

  Future<void> _logout() async {
    await Store.logout();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(context,
        MaterialPageRoute(builder: (_) => const LoginPage()), (r) => false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Akun Saya'),
          backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        ),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Card(
            child: ListTile(
              leading: const CircleAvatar(
                  radius: 28, child: Icon(Icons.person, size: 32)),
              title: Text(user?['name'] ?? '-',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('${user?['nim'] ?? '-'}\n${user?['email'] ?? '-'}'),
              isThreeLine: true,
            ),
          ),
          const SizedBox(height: 8),
          Card(
              child: ListTile(
                  leading: const Icon(Icons.edit),
                  title: const Text('Ubah Profil'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _editName)),
          Card(
              child: ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: const Text('Tentang Aplikasi'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showAboutDialog(
                      context: context,
                      applicationName: appName,
                      applicationVersion: '1.0.0',
                      children: [const Text(appTagline)]))),
          Card(
              child: ListTile(
                  leading: const Icon(Icons.logout, color: Colors.red),
                  title: const Text('Keluar',
                      style: TextStyle(color: Colors.red)),
                  onTap: _logout)),
        ]),
      );
}
