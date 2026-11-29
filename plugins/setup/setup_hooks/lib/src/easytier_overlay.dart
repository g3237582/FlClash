import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;

import 'fingerprint.dart';
import 'util.dart';

final _log = Logger('easytier_overlay');

const easyTierOverlayDir = 'core/easytier_overlay';

void applyEasyTierOverlay({required String rootDir, required String coreDir}) {
  final overlay = Directory(p.join(rootDir, easyTierOverlayDir));
  if (!overlay.existsSync()) {
    return;
  }
  final destRoot = p.join(rootDir, coreDir, 'Clash.Meta');
  if (!Directory(destRoot).existsSync()) {
    throw StateError(
      'Clash.Meta is missing at $destRoot; run '
      'git submodule update --init --recursive',
    );
  }
  var count = 0;
  for (final entity in overlay.listSync(recursive: true)) {
    if (entity is! File) continue;
    if (p.basename(entity.path) == 'SOURCE.txt') continue;
    final rel = p.relative(entity.path, from: overlay.path);
    if (p.split(rel).contains('patches')) continue;
    copyFile(entity.path, p.join(destRoot, rel));
    count++;
  }
  final ffiPatch = File(p.join(overlay.path, 'patches', 'easytier_ffi.patch'));
  if (ffiPatch.existsSync()) {
    _restoreReplacedModuleFile(
      destRoot,
      'adapter/outbound/easytier.go',
      'easytier-go',
    );
    _restoreReplacedModuleFile(
      destRoot,
      'go.mod',
      'github.com/easytier/easytier/easytier-go',
    );
    _restoreReplacedModuleFile(
      destRoot,
      'go.sum',
      'github.com/easytier/easytier/easytier-go',
    );
    _applyOverlayPatch(
      destRoot: destRoot,
      patch: ffiPatch,
      relativeFile: 'adapter/outbound/easytier.go',
    );
    _applyOverlayPatch(
      destRoot: destRoot,
      patch: File(p.join(overlay.path, 'patches', 'easytier_stub.patch')),
      relativeFile: 'adapter/outbound/easytier_stub.go',
    );
  }
  _ensurePurego(destRoot);
  _log.info('Applied EasyTier overlay ($count files) to $destRoot');
}

void _restoreReplacedModuleFile(
  String destRoot,
  String relativeFile,
  String marker,
) {
  final target = File(p.join(destRoot, relativeFile));
  if (!target.existsSync() || target.readAsStringSync().contains(marker)) {
    return;
  }
  final result = Process.runSync('git', [
    '-C',
    destRoot,
    'checkout',
    '--',
    relativeFile,
  ]);
  if (result.exitCode != 0) {
    throw StateError(
      'Could not restore $relativeFile in $destRoot: ${result.stderr}',
    );
  }
}

void _applyOverlayPatch({
  required String destRoot,
  required File patch,
  required String relativeFile,
}) {
  if (!patch.existsSync()) return;
  final target = File(p.join(destRoot, relativeFile));
  if (!target.existsSync()) {
    throw StateError('missing ${target.path}');
  }
  if (target.readAsStringSync().contains('proxy:"ffi-library,omitempty"')) {
    return;
  }
  final result = Process.runSync('patch', [
    '-d',
    destRoot,
    '-p1',
    '--forward',
    '--batch',
    '-i',
    patch.path,
  ]);
  if (result.exitCode != 0) {
    throw StateError(
      'patch ${patch.path} failed:\n${result.stdout}\n${result.stderr}',
    );
  }
}

void _ensurePurego(String destRoot) {
  final mod = File(p.join(destRoot, 'go.mod'));
  if (!mod.existsSync()) return;
  final text = mod.readAsStringSync();
  if (!text.contains('github.com/ebitengine/purego v')) {
    const anchor = '\tgithub.com/dlclark/regexp2 ';
    final index = text.indexOf(anchor);
    if (index < 0) {
      throw StateError('Clash.Meta go.mod has no regexp2 require for purego');
    }
    final lineEnd = text.indexOf('\n', index);
    mod.writeAsStringSync(
      text.replaceRange(
        lineEnd,
        lineEnd,
        '\n\tgithub.com/ebitengine/purego v0.8.4',
      ),
    );
  }
  final sum = File(p.join(destRoot, 'go.sum'));
  if (!sum.existsSync()) return;
  final sums = sum.readAsStringSync();
  if (sums.contains('github.com/ebitengine/purego v0.8.4 ')) return;
  final suffix = sums.endsWith('\n') || sums.isEmpty ? '' : '\n';
  sum.writeAsStringSync(
    '$sums$suffix'
    'github.com/ebitengine/purego v0.8.4 h1:CF7LEKg5FFOsASUj0+QwaXf8Ht6TlFxg09+S9wz0omw=\n'
    'github.com/ebitengine/purego v0.8.4/go.mod h1:iIjxzd6CiRiOG0UyXP+V1+jWqUXVjPKLAI0mRfJZTmQ=\n',
  );
}

List<String> easyTierOverlayInputs(String rootDir) {
  final overlay = Directory(p.join(rootDir, easyTierOverlayDir));
  if (!overlay.existsSync()) {
    return const [];
  }
  return collectFiles(overlay.path);
}
