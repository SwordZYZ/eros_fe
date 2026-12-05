import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Rect;

import 'package:eros_fe/common/controller/quicksearch_controller.dart';
import 'package:eros_fe/index.dart';
import 'package:file_picker/file_picker.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as path;
import 'package:share_plus/share_plus.dart';
import 'package:shared_storage/shared_storage.dart' as ss;

Future<void> importQuickSearchFromFile() async {
  late final String _fileText;
  final QuickSearchController quickSearchController = Get.find();

  if (GetPlatform.isAndroid) {
    // SAF read file
    try {
      final uriList = await ss.openDocument();
      logger.d('uriList: $uriList');
      final uri = uriList?.first;
      logger.d('result: $uri');

      if (uri != null) {
        final byte = await ss.getDocumentContent(uri);
        if (byte != null) {
          // utf8
          _fileText = utf8.decode(byte);
          logger.d('$_fileText');
        }
      }
    } catch (e, s) {
      logger.e('$e\n$s');
    }
  } else {
    final FilePickerResult? result = await FilePicker.platform.pickFiles();
    if (result != null) {
      final File _file = File(result.files.single.path!);
      logger.d(_file.path);
      _fileText = _file.readAsStringSync();
    }
  }

  if (_fileText.contains('#FEhViewer')) {
    logger.t(_fileText);
    final List<String> _importTexts = _fileText.split('\n');
    for (final element in _importTexts) {
      if (element.trim().isNotEmpty && !element.startsWith('#')) {
        quickSearchController.addText(element);
      }
    }
  }
}

Future<void> exportQuickSearchToFile() async {
  try {
    final _tempFilePath = await writeQuickSearchTempFile();
    if (_tempFilePath != null) {
      if (GetPlatform.isAndroid) {
        // SAF
        final saveToDirPath = await ss.openDocumentTree();
        if (saveToDirPath != null) {
          logger.d('$saveToDirPath');
          final bytes = File(_tempFilePath).readAsBytesSync();
          final file = await ss.createFileAsBytes(
            saveToDirPath,
            mimeType: '',
            displayName: path.basename(_tempFilePath),
            bytes: bytes,
          );
          logger.d('file: ${file?.uri}');
        }
      } else {
        if (Platform.isIOS) {
          Share.shareXFiles([
            XFile(
              _tempFilePath,
              mimeType: '*/*',
              name: path.basename(_tempFilePath),
            )
          ]);
          return;
        }

        logger.d('saveToDirPath');
        final saveToDirPath = await FilePicker.platform.getDirectoryPath(
          dialogTitle: 'Save to',
        );
        logger.d('$saveToDirPath');
        if (saveToDirPath != null) {
          final _dstPath =
              path.join(saveToDirPath, path.basename(_tempFilePath));
          File(_tempFilePath).copySync(_dstPath);
        }
      }
    }
  } catch (e) {
    showToast('$e');
    rethrow;
  }
}

Future<void> importAppDataFromFile() async {
  try {
    final String loadedStr;
    if (GetPlatform.isAndroid) {
      final uriList = await ss.openDocument();
      if (uriList == null || uriList.isEmpty) {
        return;
      }
      final bytes = await ss.getDocumentContent(uriList.first);
      if (bytes == null) {
        throw const FileSystemException('Could not read the selected backup');
      }
      loadedStr = utf8.decode(bytes);
    } else {
      final result = await FilePicker.platform.pickFiles();
      if (result == null) {
        return;
      }
      final filePath = result.files.single.path;
      if (filePath == null) {
        throw const FileSystemException('Could not read the selected backup');
      }
      loadedStr = await File(filePath).readAsString();
    }

    final contents = loadedStr.trim();
    final jsonStr = contents.startsWith('{')
        ? contents
        : utf8.decode(base64.decode(contents));
    final profile =
        Profile.fromJson(jsonDecode(jsonStr) as Map<String, dynamic>);
    final currentProfile = Global.profile;
    final restoredProfile = profile.copyWith(
      user: currentProfile.user.clone(),
      downloadConfig: profile.downloadConfig.copyWith(
        downloadLocation: currentProfile.downloadConfig.downloadLocation.oN,
      ),
    );
    await hiveHelper.saveProfile(restoredProfile);
    Global.profile = restoredProfile;
  } catch (error, stack) {
    // Decode errors can contain backup contents, including private settings.
    logger.e('App data import failed (${error.runtimeType})', stackTrace: stack);
    showToast('Could not import app data');
    return;
  }

  Get.reloadAll(force: true);
  showToast('Import success');
}

Future<void> exportAppDataToFile({
  required Rect sharePositionOrigin,
  bool base64 = true,
}) async {
  try {
    final profile = Global.profile.copyWith(user: kDefUser);
    final jsonStr = jsonEncode(profile.toJson());
    final time = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final tempFilePath =
        path.join(Global.tempPath, 'fehviewer_profile_$time.json');
    final tempFile = File(tempFilePath);
    await tempFile.writeAsString(
      base64 ? base64Encode(utf8.encode(jsonStr)) : jsonStr,
    );

    if (GetPlatform.isAndroid) {
      // SAF
      final saveToDirPath = await ss.openDocumentTree();
      if (saveToDirPath != null) {
        logger.d('$saveToDirPath');
        final bytes = tempFile.readAsBytesSync();
        final file = await ss.createFileAsBytes(
          saveToDirPath,
          mimeType: '*/*',
          displayName: path.basename(tempFilePath),
          bytes: bytes,
        );
        logger.d('file: ${file?.uri}');
      }
    } else {
      if (Platform.isIOS) {
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(tempFilePath, name: path.basename(tempFilePath))],
            sharePositionOrigin: sharePositionOrigin,
          ),
        );
        return;
      }
      logger.d('saveToDirPath');
      final saveToDirPath = await FilePicker.platform.getDirectoryPath();
      logger.d('saveToDirPath $saveToDirPath');
      if (saveToDirPath != null) {
        final destination = path.join(saveToDirPath, path.basename(tempFilePath));
        await tempFile.copy(destination);
      }
    }
  } catch (error, stack) {
    logger.e('App data export failed', error: error, stackTrace: stack);
    showToast('Could not export app data');
  }
}

Future<String?> writeQuickSearchTempFile() async {
  final QuickSearchController quickSearchController = Get.find();
  final List<String> _searchTextList = quickSearchController.searchTextList;
  if (_searchTextList.isNotEmpty) {
    final String _searchText = '#FEhViewer\n${_searchTextList.join('\n')}';
    logger.t(_searchText);

    final File _tempFile = await getTempQuickSearchFile();
    _tempFile.writeAsStringSync(_searchText);
    return _tempFile.path;
  }
  return null;
}

Future<File> getTempQuickSearchFile() async {
  final DateTime _now = DateTime.now();
  final DateFormat formatter = DateFormat('yyyyMMdd_HHmmss');
  final String _fileName = formatter.format(_now);
  return File('${Global.appDocPath}/QSearch_$_fileName.txt');
}
