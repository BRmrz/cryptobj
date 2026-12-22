import 'dart:io';

import 'package:cryptobj/crypto/note_crypto.dart';
import 'package:cryptobj/data/note_repository.dart';
import 'package:cryptobj/util/password_tools.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const pwd = 'ClaveSegura-123';

  test('crear, guardar en disco y reabrir con la clave', () async {
    final tmp = await Directory.systemTemp.createTemp('cryptobj_test_');
    addTearDown(() => tmp.delete(recursive: true));
    final repo = NoteRepository(directory: tmp);

    final created =
        await NoteCrypto.create(name: 'Mi nota', text: '', password: pwd);
    final saved = await NoteCrypto.save(created, text: 'Texto secreto ñandú 🔐');
    await repo.write(saved.file);

    // El texto plano no debe aparecer en el archivo.
    final raw = await File('${tmp.path}/${saved.file.id}.enote').readAsString();
    expect(raw.contains('secreto'), isFalse);
    expect(raw.contains('Mi nota'), isTrue); // el nombre sí es visible

    final listed = await repo.list();
    expect(listed.length, 1);

    final opened = await NoteCrypto.openWithPassword(listed.first, pwd);
    expect(opened.text, 'Texto secreto ñandú 🔐');
  });

  test('clave incorrecta lanza WrongKeyException', () async {
    final n = await NoteCrypto.create(name: 'n', text: 'x', password: pwd);
    expect(
      NoteCrypto.openWithPassword(n.file, 'otra-clave-mala'),
      throwsA(isA<WrongKeyException>()),
    );
  });

  test('archivo alterado se detecta (GCM / AAD)', () async {
    final n = await NoteCrypto.create(name: 'orig', text: 'x', password: pwd);
    // Renombrar la nota rompe el AAD de los datos.
    final tampered = n.file.copyWith(name: 'otro');
    expect(
      NoteCrypto.openWithDek(tampered, n.dek),
      throwsA(isA<WrongKeyException>()),
    );
    expect(() => NoteFile.decode('{"format":"x"}'),
        throwsA(isA<CorruptNoteException>()));
  });

  test('cambiar clave: la nueva abre, la vieja ya no', () async {
    final n = await NoteCrypto.create(name: 'n', text: 'hola', password: pwd);
    final changed = await NoteCrypto.changePassword(n, 'NuevaClave-456');
    final reopened =
        await NoteCrypto.openWithPassword(changed.file, 'NuevaClave-456');
    expect(reopened.text, 'hola');
    expect(
      NoteCrypto.openWithPassword(changed.file, pwd),
      throwsA(isA<WrongKeyException>()),
    );
  });

  test('serialización encode/decode es estable', () async {
    final n = await NoteCrypto.create(name: 'n', text: 'abc', password: pwd);
    final again = NoteFile.decode(n.file.encode());
    final opened = await NoteCrypto.openWithDek(again, n.dek);
    expect(opened.text, 'abc');
  });

  test('generador y medidor de contraseñas', () {
    final g = PasswordTools.generate();
    expect(g.length, 5 * 5 + 4);
    expect(PasswordTools.strength('abc'), 0);
    expect(PasswordTools.strength(g), greaterThanOrEqualTo(3));
  });
}
