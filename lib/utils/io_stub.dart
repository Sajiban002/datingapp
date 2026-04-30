
class File {
  File(String path) : _path = path;
  final String _path;

  String get path => _path;

  Future<bool> exists() async => false;
  Future<File> delete({bool recursive = false}) async => this;
  Future<List<int>> readAsBytes() async => const <int>[];
}

class Directory {
  Directory(String path) : _path = path;
  final String _path;

  String get path => _path;
  Future<bool> exists() async => false;
}
