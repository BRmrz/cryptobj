import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../crypto/note_crypto.dart';

/// Cada nota es un archivo `<id>.enote` en el almacenamiento privado de la app.
class NoteRepository {
  NoteRepository({Directory? directory}) : _fixedDir = directory;

  final Directory? _fixedDir;

  /// En Windows se usa la carpeta de datos de la app (AppData): `Documentos`
  /// puede estar bloqueada por el "Acceso controlado a carpetas" de Defender.
  /// En Android se mantiene la ruta original para no perder notas existentes.
  Future<Directory> _baseDirectory() => Platform.isWindows
      ? getApplicationSupportDirectory()
      : getApplicationDocumentsDirectory();

  Future<Directory> directory() async {
    final dir = _fixedDir ??
        Directory(p.join((await _baseDirectory()).path, 'cryptobj'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  File _fileFor(Directory dir, String id) => File(p.join(dir.path, '$id.enote'));

  /// Cantidad de archivos `.enote` ignorados en la última lectura por estar dañados.
  int skipped = 0;

  Future<List<NoteFile>> list() async {
    final dir = await directory();
    final notes = <NoteFile>[];
    var bad = 0;
    await for (final e in dir.list()) {
      if (e is! File || p.extension(e.path) != '.enote') continue;
      try {
        notes.add(NoteFile.decode(await e.readAsString()));
      } catch (_) {
        bad++;
      }
    }
    skipped = bad;
    notes.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return notes;
  }

  Future<void> write(NoteFile note) async {
    final dir = await directory();
    final target = _fileFor(dir, note.id);
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsString(note.encode(), flush: true);
    await tmp.rename(target.path);
  }

  Future<void> delete(String id) async {
    final dir = await directory();
    final f = _fileFor(dir, id);
    if (await f.exists()) await f.delete();
  }
}