import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/data/repositories/library_repository.dart';
import 'package:waltzjotter/data/services/backup_codec.dart';
import 'package:waltzjotter/data/services/page_codec.dart';
import 'package:waltzjotter/domain/geometry/box.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/page_content.dart';
import 'package:waltzjotter/domain/models/stroke_brush.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('wj_library_'));
  tearDown(() => dir.deleteSync(recursive: true));

  Stroke line() => Stroke.sealed(
    brush: StrokeBrush.pen,
    color: 0xFF000000,
    minWidth: 1,
    maxWidth: 3,
    unit: 1,
    samples: Float32List.fromList([0, 0, 0.5, 0, 10, 0, 0.5, 8]),
  );

  test('a new library has one notebook and one section', () {
    final repo = LibraryRepository(dir);
    expect(repo.notebooks, hasLength(1));
    expect(repo.notebooks.single.sections, hasLength(1));
    expect(File('${dir.path}/library.json').existsSync(), isTrue);
  });

  test('titles, order and page content survive a reload', () {
    final repo = LibraryRepository(dir);
    final notebook = repo.addNotebook('Work');
    final section = repo.addSection(notebook, 'Meetings');
    final page = repo.addPage(section, 'Monday');
    page.title = 'Monday standup';
    repo
      ..saveIndex()
      ..savePage(page, PageContent([line()]))
      // Saving again replaces the existing files.
      ..savePage(page, PageContent([line(), line()]));

    final again = LibraryRepository(dir);
    expect(again.notebooks.map((n) => n.title), ['My notebook', 'Work']);
    final loaded = again.notebooks[1].sections[1].pages.single;
    expect(loaded.title, 'Monday standup');
    expect(again.loadPage(loaded).objects, hasLength(2));
    expect(
      dir.listSync(recursive: true).where((f) => f.path.endsWith('.tmp')),
      isEmpty,
    );
  });

  test('deleting a section deletes its page files', () {
    final repo = LibraryRepository(dir);
    final notebook = repo.notebooks.single;
    final section = repo.addSection(notebook, 'Temp');
    final page = repo.addPage(section, 'Scratch');
    repo.savePage(page, PageContent([line()]));
    final file = File('${dir.path}/pages/${page.id}.wjp');
    expect(file.existsSync(), isTrue);

    repo.deleteSection(notebook, section);
    expect(file.existsSync(), isFalse);
    expect(LibraryRepository(dir).notebooks.single.sections, hasLength(1));
  });

  test('theme defaults to system; a corrupt settings file is kept aside', () {
    expect(LibraryRepository(dir).theme.value, 'system');
    File('${dir.path}/settings.json').writeAsStringSync('{not json');
    expect(LibraryRepository(dir).theme.value, 'system');
    expect(
      dir.listSync().map((f) => f.path).where((p) => p.contains('corrupt')),
      hasLength(1),
    );
  });

  test('preferences are saved together and reloaded', () {
    final repo = LibraryRepository(dir);
    expect(repo.grid.value, 'none');
    expect(repo.paletteSide.value, 'right');
    repo.theme.value = 'dark';
    repo.grid.value = 'lines';
    repo.paletteSide.value = 'left';
    repo.pressureCurve.value = 'firm';
    repo.penButton.value = 'lasso';
    repo.prediction.value = 'off';
    repo.sheets.value = 'off';
    final again = LibraryRepository(dir);
    expect(again.pressureCurve.value, 'firm');
    expect(again.penButton.value, 'lasso');
    expect(again.prediction.value, 'off');
    expect(again.sheets.value, 'off');
    expect(again.theme.value, 'dark');
    expect(again.grid.value, 'lines');
    expect(again.paletteSide.value, 'left');
  });

  test('moving the library copies it and keeps the original', () {
    final home = Directory('${dir.path}/home');
    final repo = LibraryRepository(home);
    final page = repo.addPage(repo.notebooks.first.sections.first, 'Moved');
    repo.savePage(page, PageContent([line()]));
    final image = repo.saveImage(
      Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
    );

    final cloud = Directory('${dir.path}/cloud');
    repo.moveLibraryTo(cloud);

    final moved = LibraryRepository(cloud, settingsDir: home);
    final copy = moved.notebooks.first.sections.first.pages.single;
    expect(copy.title, 'Moved');
    expect(moved.loadPage(copy).objects, hasLength(1));
    expect(moved.loadImage(image), isNotNull);
    expect(
      LibraryRepository(home).notebooks.first.sections.first.pages,
      hasLength(1),
      reason: 'the original stays',
    );
    expect(
      File('${home.path}/settings.json').readAsStringSync(),
      contains('cloud'),
    );
    expect(File('${cloud.path}/settings.json').existsSync(), isFalse);
  });

  test('moving to a folder with a library uses it as it is', () {
    final other = Directory('${dir.path}/other');
    LibraryRepository(other).addNotebook('Theirs');
    final repo = LibraryRepository(Directory('${dir.path}/home'));
    repo.moveLibraryTo(other);
    expect(
      LibraryRepository(other).notebooks.map((n) => n.title).last,
      'Theirs',
    );
  });

  test('an unknown preference value falls back to the default', () {
    File('${dir.path}/settings.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('{"grid": "hex", "theme": 3}');
    final repo = LibraryRepository(dir);
    expect(repo.grid.value, 'none');
    expect(repo.theme.value, 'system');
  });

  test('a corrupt index is kept aside, not overwritten', () {
    File('${dir.path}/library.json').writeAsStringSync('{"version": 1, "no');
    final repo = LibraryRepository(dir);
    expect(repo.notebooks, hasLength(1));
    final aside = dir.listSync().where((f) => f.path.contains('.corrupt-'));
    expect(aside, hasLength(1));
    expect(File(aside.single.path).readAsStringSync(), '{"version": 1, "no');
  });

  test('ids that could escape the pages folder are rejected', () {
    File('${dir.path}/library.json').writeAsStringSync(
      '{"version":1,"notebooks":[{"id":"..","title":"x","sections":[]}]}',
    );
    LibraryRepository(dir).notebooks;
    expect(
      dir.listSync().where((f) => f.path.contains('.corrupt-')),
      hasLength(1),
    );
  });

  test('a corrupt page is kept aside and reported', () {
    final repo = LibraryRepository(dir);
    final page = repo.addPage(repo.notebooks.single.sections.single, 'Bad');
    File('${dir.path}/pages/${page.id}.wjp')
      ..createSync(recursive: true)
      ..writeAsStringSync('nope');
    expect(() => repo.loadPage(page), throwsFormatException);
    expect(repo.loadPage(page).objects, isEmpty);
  });

  test('images round trip by id; bad ids read nothing', () {
    final repo = LibraryRepository(dir);
    final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3]);
    final id = repo.saveImage(png);
    expect(id, endsWith('.png'));
    expect(LibraryRepository(dir).loadImage(id), orderedEquals(png));
    expect(repo.loadImage('../library.json'), isNull);
    expect(repo.loadImage('nothere.png'), isNull);
    expect(
      () => repo.saveImage(Uint8List.fromList([0x42, 0x4D, 0, 0])), // BMP
      throwsFormatException,
    );
  });

  test('a backup imports beside the library with fresh ids', () {
    final repo = LibraryRepository(dir);
    final section = repo.notebooks.single.sections.single;
    final page = repo.addPage(section, 'Sketch');
    final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 9]);
    final imageId = repo.saveImage(png);
    repo
      ..savePage(page, PageContent([line()]))
      ..saveThumbnail(page, png);
    final backup = repo.exportBackup();

    final other = Directory.systemTemp.createTempSync('wj_restore_');
    addTearDown(() => other.deleteSync(recursive: true));
    final restored = LibraryRepository(other);
    final added = restored.importBackup(backup);
    expect(restored.notebooks, hasLength(2)); // its own plus the backup's
    final copy = added.single.sections.single.pages.single;
    expect(copy.title, 'Sketch');
    expect(copy.id, isNot(page.id));
    expect(restored.loadPage(copy).objects, hasLength(1));
    expect(restored.thumbnailFile(copy).existsSync(), isTrue);
    expect(restored.loadImage(imageId), orderedEquals(png));

    // It survives a reload, and importing into the source adds a copy.
    expect(LibraryRepository(other).notebooks, hasLength(2));
    repo.importBackup(backup);
    expect(repo.notebooks, hasLength(2));
    expect(repo.loadPage(page).objects, hasLength(1)); // original intact
  });

  test('a damaged backup changes nothing', () {
    final repo = LibraryRepository(dir);
    final page = repo.addPage(repo.notebooks.single.sections.single, 'P');
    repo.savePage(page, PageContent([line()]));
    final backup = repo.exportBackup();
    final before = File('${dir.path}/library.json').readAsStringSync();

    expect(
      () => repo.importBackup(Uint8List.fromList([1, 2, 3])),
      throwsFormatException,
    );
    // A valid container whose page blob is damaged.
    final files = BackupCodec.decode(backup);
    files['pages/${page.id}.wjp'] = Uint8List.fromList([0, 1, 2, 3]);
    expect(
      () => repo.importBackup(BackupCodec.encode(files)),
      throwsFormatException,
    );
    expect(repo.notebooks, hasLength(1));
    expect(File('${dir.path}/library.json').readAsStringSync(), before);
  });

  test('deleting a page deletes both thumbnails; backups skip the dark', () {
    final repo = LibraryRepository(dir);
    final section = repo.notebooks.single.sections.single;
    final page = repo.addPage(section, 'P');
    final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47]);
    repo
      ..saveThumbnail(page, png)
      ..saveThumbnail(page, png, dark: true);
    expect(repo.thumbnailFile(page).existsSync(), isTrue);
    expect(repo.thumbnailFile(page, dark: true).existsSync(), isTrue);
    expect(
      BackupCodec.decode(repo.exportBackup()).keys
          .where((k) => k.startsWith('thumbs/')),
      ['thumbs/${page.id}.png'],
    );
    repo.deletePage(section, page);
    expect(repo.thumbnailFile(page).existsSync(), isFalse);
    expect(repo.thumbnailFile(page, dark: true).existsSync(), isFalse);
  });

  test('saving stores the page text; old pages are filled in once', () {
    const box = Box(x: 0, y: 0, width: 10, height: 10);
    final repo = LibraryRepository(dir);
    final section = repo.notebooks.single.sections.single;
    final saved = repo.addPage(section, 'New');
    repo.savePage(saved, PageContent([StickyNote(box: box, text: 'hello')]));
    expect(
      LibraryRepository(dir).notebooks.single.sections.single.pages.first.text,
      'hello',
    );

    // A page saved before search: blob on disk, no text in the index.
    final old = repo.addPage(section, 'Old');
    File('${dir.path}/pages/${old.id}.wjp').writeAsBytesSync(
      PageCodec.encode(PageContent([TextBlock(box: box, text: 'legacy')])),
    );
    final reloaded = LibraryRepository(dir);
    final page = reloaded.notebooks.single.sections.single.pages.last;
    expect(page.text, isNull);
    reloaded.fillSearchText();
    expect(page.text, 'legacy');
    expect(
      LibraryRepository(dir).notebooks.single.sections.single.pages.last.text,
      'legacy',
    );
  });
}
