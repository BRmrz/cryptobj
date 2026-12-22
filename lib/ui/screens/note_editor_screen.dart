import 'package:flutter/material.dart';
import '../../crypto/note_crypto.dart';
import '../../data/note_repository.dart';
import '../../security/biometric_vault.dart';
import '../../util/password_tools.dart';

class NoteEditorScreen extends StatefulWidget {
  const NoteEditorScreen({
    super.key,
    required this.repo,
    required this.vault,
    required this.bioSupported,
    required this.note,
  });

  final NoteRepository repo;
  final BiometricVault vault;
  final bool bioSupported;
  final UnlockedNote note;

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  late final TextEditingController _textCtrl;
  late UnlockedNote _note;
  bool _bioEnabled = false;
  bool _saving = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _note = widget.note;
    _textCtrl = TextEditingController(text: _note.text);
    _textCtrl.addListener(() => _dirty = true);
    _loadBio();
  }

  Future<void> _loadBio() async {
    final on = await widget.vault.isEnabled(_note.file.id);
    if (mounted) setState(() => _bioEnabled = on);
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      _note = await NoteCrypto.save(_note, text: _textCtrl.text);
      await widget.repo.write(_note.file);
      _dirty = false;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Nota guardada cifrada')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al guardar: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _changePassword() async {
    final p1 = TextEditingController();
    final p2 = TextEditingController();
    var obscure = true;
    String? error;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Cambiar clave de cifrado'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: p1,
                obscureText: obscure,
                decoration: const InputDecoration(labelText: 'Nueva clave'),
                onChanged: (_) => setLocal(() {}),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: p2,
                obscureText: obscure,
                decoration: const InputDecoration(labelText: 'Confirmar'),
              ),
              TextButton(
                onPressed: () {
                  final g = PasswordTools.generate();
                  p1.text = g;
                  p2.text = g;
                  setLocal(() => obscure = false);
                },
                child: const Text('Generar clave'),
              ),
              if (error != null)
                Text(
                  error!,
                  style: const TextStyle(fontSize: 12, color: Colors.redAccent),
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () {
                if (p1.text.length < 8) {
                  setLocal(() => error = 'La clave debe tener al menos 8 caracteres.');
                } else if (p1.text != p2.text) {
                  setLocal(() => error = 'Las claves no coinciden.');
                } else {
                  Navigator.pop(ctx, true);
                }
              },
              child: const Text('Aplicar'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;

    try {
      _note = await NoteCrypto.changePassword(_note, p1.text);
      await widget.repo.write(_note.file);
      await widget.vault.disable(_note.file.id);
      setState(() => _bioEnabled = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Clave actualizada. Vuelva a activar desbloqueo rápido si lo desea.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _toggleBio() async {
    if (!widget.bioSupported) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Este dispositivo no admite desbloqueo biométrico o PIN')),
      );
      return;
    }
    if (_bioEnabled) {
      await widget.vault.disable(_note.file.id);
      setState(() => _bioEnabled = false);
      return;
    }
    final ok = await widget.vault.enable(_note.file.id, _note.dek);
    if (ok && mounted) setState(() => _bioEnabled = true);
  }

  Future<bool> _onWillPop() async {
    if (!_dirty) return true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cambios sin guardar'),
        content: const Text('¿Salir sin guardar?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Seguir editando')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Salir')),
        ],
      ),
    );
    return leave ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _onWillPop() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_note.file.name),
          actions: [
            if (_saving)
              const Padding(
                padding: EdgeInsets.all(16),
                child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else
              IconButton(icon: const Icon(Icons.save), tooltip: 'Guardar', onPressed: _save),
            PopupMenuButton<String>(
              onSelected: (v) {
                switch (v) {
                  case 'pwd':
                    _changePassword();
                    break;
                  case 'bio':
                    _toggleBio();
                    break;
                  case 'lock':
                    Navigator.of(context).pop();
                    break;
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'pwd', child: Text('Cambiar clave de cifrado')),
                PopupMenuItem(
                  value: 'bio',
                  child: Text(_bioEnabled ? 'Desactivar desbloqueo rápido' : 'Activar huella / PIN'),
                ),
                const PopupMenuItem(value: 'lock', child: Text('Cerrar y bloquear')),
              ],
            ),
          ],
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_bioEnabled)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                color: Colors.green.withValues(alpha: 0.12),
                child: const Row(
                  children: [
                    Icon(Icons.fingerprint, size: 18, color: Colors.lightGreen),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Desbloqueo rápido activo en este dispositivo',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  controller: _textCtrl,
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  decoration: const InputDecoration(
                    hintText: 'Escriba su nota cifrada…',
                    alignLabelWithHint: true,
                  ),
                  style: const TextStyle(fontSize: 16, height: 1.45),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Text(
                'Archivo: ${_note.file.id}.enote · Contenido cifrado con AES-256-GCM',
                style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: 0.45)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}