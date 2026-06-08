/// Раскладка фотоальбома в виде «сетки-конструктора».
///
/// Базовая сетка — 3 колонки. Каждое фото занимает прямоугольный блок из
/// ячеек: 1×1 (обычное), 2×1 (широкое), 1×2 (высокое), 2×2 (большое — 4
/// ячейки) или 3×3 (во всю ширину — 9 ячеек). Плитки укладываются жадным
/// алгоритмом «сверху-слева», поэтому раскладка всегда детерминирована и без
/// наложений.
///
/// `photoAlbum` (список URL) остаётся источником правды о том, какие фото
/// есть. `albumLayout` хранит размеры/порядок плиток и может отсутствовать —
/// тогда альбом показывается обычной сеткой 1×1. [AlbumLayout.reconcile]
/// сводит их вместе и самовосстанавливается, если фото добавили/удалили в
/// обход конструктора.
library;

/// Базовое число колонок сетки альбома.
const int kAlbumColumns = 3;

/// Пресеты размеров плитки.
enum AlbumTileSize { small, wide, tall, large, showcase }

extension AlbumTileSizeX on AlbumTileSize {
  /// Ширина в ячейках.
  int get w {
    switch (this) {
      case AlbumTileSize.small:
        return 1;
      case AlbumTileSize.wide:
        return 2;
      case AlbumTileSize.tall:
        return 1;
      case AlbumTileSize.large:
        return 2;
      case AlbumTileSize.showcase:
        return 3;
    }
  }

  /// Высота в ячейках.
  int get h {
    switch (this) {
      case AlbumTileSize.small:
        return 1;
      case AlbumTileSize.wide:
        return 1;
      case AlbumTileSize.tall:
        return 2;
      case AlbumTileSize.large:
        return 2;
      case AlbumTileSize.showcase:
        return 3;
    }
  }

  String get label {
    switch (this) {
      case AlbumTileSize.small:
        return 'Обычное';
      case AlbumTileSize.wide:
        return 'Широкое';
      case AlbumTileSize.tall:
        return 'Высокое';
      case AlbumTileSize.large:
        return 'Большое';
      case AlbumTileSize.showcase:
        return 'Во всю ширину';
    }
  }

  /// Сколько ячеек занимает плитка.
  int get cells => w * h;
}

/// Подбирает ближайший пресет по ширине/высоте. Неизвестные комбинации
/// сводятся к [AlbumTileSize.small].
AlbumTileSize albumTileSizeFromWH(int w, int h) {
  for (final s in AlbumTileSize.values) {
    if (s.w == w && s.h == h) return s;
  }
  return AlbumTileSize.small;
}

/// Один элемент альбома: фото (или GIF) и его размер в сетке.
class AlbumTile {
  const AlbumTile({
    required this.url,
    this.w = 1,
    this.h = 1,
    this.isGif = false,
  });

  final String url;

  /// Ширина/высота в ячейках (1..3).
  final int w;
  final int h;

  /// Анимированный GIF (показываем бейдж, не пережимаем).
  final bool isGif;

  AlbumTileSize get size => albumTileSizeFromWH(w, h);

  AlbumTile copyWith({int? w, int? h, bool? isGif}) => AlbumTile(
        url: url,
        w: w ?? this.w,
        h: h ?? this.h,
        isGif: isGif ?? this.isGif,
      );

  AlbumTile withSize(AlbumTileSize s) =>
      AlbumTile(url: url, w: s.w, h: s.h, isGif: isGif);

  Map<String, dynamic> toMap() => {
        'url': url,
        'w': w,
        'h': h,
        if (isGif) 'gif': true,
      };

  static AlbumTile fromMap(Map<String, dynamic> m) {
    final rawW = (m['w'] as num?)?.toInt() ?? 1;
    final rawH = (m['h'] as num?)?.toInt() ?? 1;
    return AlbumTile(
      url: (m['url'] ?? '').toString(),
      w: rawW.clamp(1, kAlbumColumns),
      h: rawH.clamp(1, kAlbumColumns),
      isGif: m['gif'] == true || _looksLikeGif((m['url'] ?? '').toString()),
    );
  }
}

bool _looksLikeGif(String url) {
  final u = url.toLowerCase();
  return u.contains('.gif');
}

/// Плитка, размещённая в сетке по координатам (col, row).
class PlacedTile {
  const PlacedTile({
    required this.tile,
    required this.col,
    required this.row,
    required this.index,
  });

  final AlbumTile tile;
  final int col;
  final int row;

  /// Индекс плитки в исходном списке — нужен конструктору для перестановки.
  final int index;
}

/// Результат упаковки: размещённые плитки и число строк сетки.
class PackedAlbum {
  const PackedAlbum({
    required this.tiles,
    required this.rows,
    required this.columns,
  });

  final List<PlacedTile> tiles;
  final int rows;
  final int columns;

  bool get isEmpty => tiles.isEmpty;
}

class AlbumLayout {
  AlbumLayout._();

  /// Сводит список URL и сохранённую раскладку:
  ///  • выкидывает плитки, чьих фото больше нет;
  ///  • добавляет новые фото (которых нет в раскладке) как обычные 1×1
  ///    в порядке [album];
  ///  • убирает дубликаты.
  static List<AlbumTile> reconcile(
    List<String> album,
    List<AlbumTile> stored,
  ) {
    final inAlbum = album.toSet();
    final result = <AlbumTile>[];
    final seen = <String>{};
    for (final t in stored) {
      if (t.url.isEmpty) continue;
      if (inAlbum.contains(t.url) && seen.add(t.url)) {
        result.add(t);
      }
    }
    for (final url in album) {
      if (url.isEmpty) continue;
      if (seen.add(url)) {
        result.add(AlbumTile(url: url, isGif: _looksLikeGif(url)));
      }
    }
    return result;
  }

  /// Парсит `albumLayout` из Firestore (список map).
  static List<AlbumTile> parse(dynamic raw) {
    if (raw is! List) return const [];
    final out = <AlbumTile>[];
    for (final e in raw) {
      if (e is Map) {
        out.add(AlbumTile.fromMap(Map<String, dynamic>.from(e)));
      }
    }
    return out;
  }

  static List<Map<String, dynamic>> serialize(List<AlbumTile> tiles) =>
      tiles.map((t) => t.toMap()).toList();

  /// Жадная упаковка «сверху-слева» в сетку из [columns] колонок.
  /// Для каждой плитки ищем самую верхнюю-левую свободную позицию, куда она
  /// помещается целиком (с учётом ширины/высоты), и занимаем ячейки.
  static PackedAlbum pack(List<AlbumTile> tiles, {int columns = kAlbumColumns}) {
    final occ = <List<bool>>[]; // occ[row][col] = занято

    void ensureRows(int upTo) {
      while (occ.length <= upTo) {
        occ.add(List<bool>.filled(columns, false));
      }
    }

    bool fits(int col, int row, int w, int h) {
      if (col < 0 || col + w > columns) return false;
      ensureRows(row + h - 1);
      for (var r = row; r < row + h; r++) {
        for (var c = col; c < col + w; c++) {
          if (occ[r][c]) return false;
        }
      }
      return true;
    }

    void fill(int col, int row, int w, int h) {
      ensureRows(row + h - 1);
      for (var r = row; r < row + h; r++) {
        for (var c = col; c < col + w; c++) {
          occ[r][c] = true;
        }
      }
    }

    final placed = <PlacedTile>[];
    for (var i = 0; i < tiles.length; i++) {
      final t = tiles[i];
      final w = t.w.clamp(1, columns);
      final h = t.h.clamp(1, columns);
      var row = 0;
      var done = false;
      while (!done) {
        for (var col = 0; col + w <= columns; col++) {
          if (fits(col, row, w, h)) {
            fill(col, row, w, h);
            placed.add(PlacedTile(tile: t, col: col, row: row, index: i));
            done = true;
            break;
          }
        }
        if (!done) {
          row++;
          // Предохранитель от бесконечного цикла.
          if (row > tiles.length * h + columns + 5) {
            fill(0, row, w, h);
            placed.add(PlacedTile(tile: t, col: 0, row: row, index: i));
            done = true;
          }
        }
      }
    }

    return PackedAlbum(tiles: placed, rows: occ.length, columns: columns);
  }
}
