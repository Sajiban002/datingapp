
class StickerPack {
  final String id;
  final String title;
  final String emoji;
  final List<StickerItem> items;

  const StickerPack({
    required this.id,
    required this.title,
    required this.emoji,
    required this.items,
  });
}

class StickerItem {
  final String id;
  final String label;
  const StickerItem(this.id, this.label);

  String get url =>
      'https://fonts.gstatic.com/s/e/notoemoji/latest/$id/512.webp';

  String get previewUrl =>
      'https://fonts.gstatic.com/s/e/notoemoji/latest/$id/128.png';
}

const List<StickerPack> stickerCatalog = [
  StickerPack(
    id: 'love',
    title: 'Любовь',
    emoji: '💘',
    items: [
      StickerItem('1f970', 'влюблённое лицо'),
      StickerItem('1f60d', 'глаза-сердца'),
      StickerItem('1f618', 'поцелуй'),
      StickerItem('2764_fe0f', 'сердце'),
      StickerItem('1f495', 'два сердца'),
      StickerItem('1f493', 'бьющееся сердце'),
      StickerItem('1f496', 'искрящееся сердце'),
      StickerItem('1f497', 'растущее сердце'),
      StickerItem('1f498', 'сердце со стрелой'),
      StickerItem('1f49e', 'сердца в обнимку'),
      StickerItem('1f49f', 'сердце в рамке'),
      StickerItem('1f48c', 'любовное письмо'),
      StickerItem('1f339', 'роза'),
      StickerItem('1f490', 'букет'),
    ],
  ),
  StickerPack(
    id: 'mood',
    title: 'Настроение',
    emoji: '😎',
    items: [
      StickerItem('1f600', 'улыбка'),
      StickerItem('1f602', 'смех до слёз'),
      StickerItem('1f923', 'катается от смеха'),
      StickerItem('1f60e', 'в очках'),
      StickerItem('1f929', 'со звёздами'),
      StickerItem('1f643', 'перевёрнутая улыбка'),
      StickerItem('1f60f', 'ухмылка'),
      StickerItem('1f914', 'задумчивый'),
      StickerItem('1f610', 'нейтральное'),
      StickerItem('1fae0', 'тает'),
      StickerItem('1fae1', 'салют'),
      StickerItem('1fae3', 'подглядывает'),
      StickerItem('1f979', 'растрогался'),
      StickerItem('1f62d', 'рыдает'),
      StickerItem('1f621', 'злой'),
      StickerItem('1f92f', 'взорвался'),
      StickerItem('1f62e_200d_1f4a8', 'уходит в туман'),
    ],
  ),
  StickerPack(
    id: 'funny',
    title: 'Хулиганы',
    emoji: '🤡',
    items: [
      StickerItem('1f921', 'клоун'),
      StickerItem('1f47b', 'призрак'),
      StickerItem('1f480', 'череп'),
      StickerItem('1f479', 'огр'),
      StickerItem('1f47d', 'пришелец'),
      StickerItem('1f47e', 'инвейдер'),
      StickerItem('1f916', 'робот'),
      StickerItem('1f4a9', 'покашку'),
      StickerItem('1f648', 'обезьянка не вижу'),
      StickerItem('1f649', 'обезьянка не слышу'),
      StickerItem('1f64a', 'обезьянка молчу'),
      StickerItem('1f608', 'чёрт'),
      StickerItem('1f47f', 'красный чёрт'),
    ],
  ),
  StickerPack(
    id: 'hands',
    title: 'Руки',
    emoji: '👋',
    items: [
      StickerItem('1f44b', 'привет'),
      StickerItem('1f44c', 'ok'),
      StickerItem('1f44d', 'палец вверх'),
      StickerItem('1f44e', 'палец вниз'),
      StickerItem('1f44f', 'аплодисменты'),
      StickerItem('1f91d', 'рукопожатие'),
      StickerItem('1f90c', 'щепотка'),
      StickerItem('1f91e', 'скрещённые пальцы'),
      StickerItem('1faf0', 'коробочка жестом'),
      StickerItem('1faf1', 'ладонь вправо'),
      StickerItem('1faf2', 'ладонь влево'),
      StickerItem('1f64f', 'ладошки'),
      StickerItem('1f4aa', 'мышца'),
    ],
  ),
  StickerPack(
    id: 'nature',
    title: 'Природа',
    emoji: '🌸',
    items: [
      StickerItem('1f525', 'огонь'),
      StickerItem('2b50', 'звезда'),
      StickerItem('1f31f', 'блестящая звезда'),
      StickerItem('2728', 'искры'),
      StickerItem('1f389', 'праздник'),
      StickerItem('1f38a', 'конфетти'),
      StickerItem('1f4af', '100'),
      StickerItem('1f308', 'радуга'),
      StickerItem('2600_fe0f', 'солнце'),
      StickerItem('2601_fe0f', 'облако'),
      StickerItem('26a1', 'молния'),
      StickerItem('2744_fe0f', 'снежинка'),
      StickerItem('1f338', 'сакура'),
      StickerItem('1f33c', 'ромашка'),
    ],
  ),
  StickerPack(
    id: 'animals',
    title: 'Зверьё',
    emoji: '🐶',
    items: [
      StickerItem('1f436', 'собака'),
      StickerItem('1f431', 'кот'),
      StickerItem('1f98a', 'лиса'),
      StickerItem('1f43c', 'панда'),
      StickerItem('1f984', 'единорог'),
      StickerItem('1f438', 'лягушка'),
      StickerItem('1f989', 'сова'),
      StickerItem('1f41d', 'пчела'),
      StickerItem('1f419', 'осьминог'),
      StickerItem('1f433', 'кит'),
      StickerItem('1f427', 'пингвин'),
      StickerItem('1f42d', 'мышь'),
      StickerItem('1f98b', 'бабочка'),
    ],
  ),
];
