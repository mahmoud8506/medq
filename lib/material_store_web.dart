String safeFileName(String name) => name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');

Future<String> materialsDirLabel() async => 'inside medq.db (web build)';

Future<String?> storeMaterialFile(String name, List<int> bytes,
        {String moduleName = 'Module', String? topicName}) async =>
    null;

Future<String?> renameModuleFolder(String oldName, String newName) async => null;

Future<bool> openMaterialsFolder() async => false;


Future<String?> storeChapterImage(String name, List<int> bytes,
        {required String bookName, required String chapterName}) async =>
    null;

Future<void> deleteChapterFolder(String bookName, String chapterName) async {}
