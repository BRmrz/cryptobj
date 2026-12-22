import 'package:flutter/material.dart';
import '../../crypto/note_crypto.dart';
import '../../data/note_repository.dart';
import '../../security/biometric_vault.dart';
import '../../util/password_tools.dart';
import 'note_editor_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _repo = NoteRepository();
  final _vault = BiometricVault();
  List<NoteFile> _notes = [];
  bool _loading = true;
  bool _bioSupported = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    _bioSupported = await _vault.isSupported();
    await _reload();
  }

  Future<void> _reload() async {
    setState(() => _loading = true);
    final list = await _repo.list();
    if (!mounted) return;
    setState(() {
      _notes = list;
      _loading = false;
    });
    if (_repo.skipped > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${_repo.skipped} archivo(s) .enote dañado(s) fueron ignorados.',
          ),
        ),
      );
    }
  }

  String _fmtDate(DateTime d) {
    final l = d.toLocal();
  return '${l.day.toString().padLeft(2, '0')}/${l.month.toString().padLeft(2, '0')}/${l.year} '
      '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _createNote() async {
    final nameCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final pass2Ctrl = TextEditingController();
    var generated = false;
    var obscure = true;
    String? error;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final strength = PasswordTools.strength(passCtrl.text);
          return AlertDialog(
            title: const Text('Nueva nota cifrada'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Nombre'),
                    textCapitalization: TextCapitalization.sentences,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: passCtrl,
                    obscureText: obscure,
                    decoration: InputDecoration(
                      labelText: 'Clave de cifrado',
                      suffixIcon: IconButton(
                        icon: Icon(obscure ? Icons.visibility : Icons.visibility_off),
                        onPressed: () => setLocal(() => obscure = !obscure),
                      ),
                    ),
                    onChanged: (_) => setLocal(() {}),
                  ),
                  if (passCtrl.text.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        PasswordTools.strengthLabel(strength),
                        style: TextStyle(
                          color: [Colors.red, Colors.orange, Colors.amber, Colors.lightGreen, Colors.green][strength],
                          fontSize: 12,
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: pass2Ctrl,
                    obscureText: obscure,
                    decoration: const InputDecoration(labelText: 'Confirmar clave'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () {
                      final g = PasswordTools.generate();
                      passCtrl.text = g;
                      pass2Ctrl.text = g;
                      generated = true;
                      setLocal(() => obscure = false);
                    },
                    icon: const Icon(Icons.key),
                    label: const Text('Generar clave segura'),
                  ),
                  if (generated)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'Guarde esta clave en un lugar seguro. Sin ella no podrá abrir la nota.',
                        style: TextStyle(fontSize: 12, color: Colors.amber),
                      ),
                    ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        error!,
                        style: const TextStyle(fontSize: 12, color: Colors.redAccent),
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
              FilledButton(
                onPressed: () {
                  String? msg;
                  if (nameCtrl.text.trim().isEmpty) {
                    msg = 'Escriba un nombre para la nota.';
                  } else if (passCtrl.text.length < 8) {
                    msg = 'La clave debe tener al menos 8 caracteres.';
                  } else if (passCtrl.text != pass2Ctrl.text) {
                    msg = 'Las claves no coinciden.';
                  }
                  if (msg != null) {
                    setLocal(() => error = msg);
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
                child: const Text('Crear'),
              ),
            ],
          );
        },
      ),
    );

    if (ok != true || !mounted) return;

    try {
      final unlocked = await NoteCrypto.create(
        name: nameCtrl.text.trim(),
        text: '',
        password: passCtrl.text,
      );
      await _repo.write(unlocked.file);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => NoteEditorScreen(
            repo: _repo,
            vault: _vault,
            bioSupported: _bioSupported,
            note: unlocked,
          ),
        ),
      );
      await _reload();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al crear: $e')),
        );
      }
    }
  }

  Future<void> _openNote(NoteFile file) async {
    final passCtrl = TextEditingController();
    var obscure = true;
    final bioOn = await _vault.isEnabled(file.id);
    if (!mounted) return;

    final unlocked = await showDialog<UnlockedNote>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(file.name),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (bioOn && _bioSupported) ...[
                FilledButton.icon(
                  onPressed: () async {
                    final dek = await _vault.unlock(file.id);
                    if (dek == null) return;
                    try {
                      final note = await NoteCrypto.openWithDek(file, dek);
                      if (ctx.mounted) Navigator.pop(ctx, note);
                    } catch (_) {
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(content: Text('No se pudo abrir con desbloqueo rápido')),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.fingerprint),
                  label: const Text('Huella / PIN del dispositivo'),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Row(children: [
                    Expanded(child: Divider()),
                    Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('o')),
                    Expanded(child: Divider()),
                  ]),
                ),
              ],
              TextField(
                controller: passCtrl,
                obscureText: obscure,
                decoration: InputDecoration(
                  labelText: 'Clave de cifrado',
                  suffixIcon: IconButton(
                    icon: Icon(obscure ? Icons.visibility : Icons.visibility_off),
                    onPressed: () => setLocal(() => obscure = !obscure),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                try {
                  final note = await NoteCrypto.openWithPassword(file, passCtrl.text);
                  if (ctx.mounted) Navigator.pop(ctx, note);
                } on WrongKeyException {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      const SnackBar(content: Text('Clave incorrecta')),
                    );
                  }
                } catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('$e')));
                  }
                }
              },
              child: const Text('Abrir'),
            ),
          ],
        ),
      ),
    );

    if (unlocked == null || !mounted) return;

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => NoteEditorScreen(
          repo: _repo,
          vault: _vault,
          bioSupported: _bioSupported,
          note: unlocked,
        ),
      ),
    );
    await _reload();
  }

  Future<void> _deleteNote(NoteFile file) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar nota'),
        content: Text('¿Eliminar "${file.name}"? No se puede deshacer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _repo.delete(file.id);
    await _vault.disable(file.id);
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Icon(Icons.lock_outline, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 10),
            const Text('Cryptobj'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _reload,
            tooltip: 'Actualizar',
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _notes.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.shield_outlined, size: 64, color: Colors.white24),
                        const SizedBox(height: 16),
                        const Text(
                          'Sin notas aún',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Cree una nota cifrada. El contenido se guarda en archivos .enote ilegibles sin su clave.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.6)),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _reload,
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _notes.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final n = _notes[i];
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
                            child: const Icon(Icons.description_outlined),
                          ),
                          title: Text(n.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                            'Actualizada: ${_fmtDate(n.updatedAt)}\n'
                            'Solo el nombre es visible; el texto está cifrado.',
                            style: const TextStyle(fontSize: 12),
                          ),
                          isThreeLine: true,
                          onTap: () => _openNote(n),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                            onPressed: () => _deleteNote(n),
                          ),
                        ),
                      );
                    },
                  ),
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createNote,
        icon: const Icon(Icons.add),
        label: const Text('Nueva nota'),
      ),
    );
  }
}