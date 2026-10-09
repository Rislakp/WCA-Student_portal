import 'dart:io';

void main() {
  final dir = Directory('lib');
  final allFiles = dir.listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();
      
  final allFilePaths = allFiles.map((f) => f.path).toList();
  final unusedFiles = <String>[];
  
  for (final file in allFiles) {
    if (file.path.contains('main.dart')) continue;
    
    final fileName = file.path.split(Platform.pathSeparator).last;
    final fileContent = file.readAsStringSync();
    
    // Check if the file is imported anywhere
    bool isImported = false;
    for (final otherFile in allFiles) {
      if (otherFile.path == file.path) continue;
      
      final otherContent = otherFile.readAsStringSync();
      // We do a simple check for the file name in the imports
      if (otherContent.contains(fileName)) {
        isImported = true;
        break;
      }
    }
    
    if (!isImported) {
      unusedFiles.add(file.path);
    }
  }
  
  print('--- Potentially Unused Files ---');
  for (final file in unusedFiles) {
    print(file);
  }
}
