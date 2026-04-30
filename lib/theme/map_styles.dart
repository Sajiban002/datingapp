
const String mapStyleLightPastel = r'''
[
  {"elementType":"geometry","stylers":[{"color":"#f4ecdf"}]},
  {"elementType":"labels.icon","stylers":[{"visibility":"off"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#7d6e5b"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#f4ecdf"}]},
  {"featureType":"administrative","elementType":"geometry","stylers":[{"visibility":"off"}]},
  {"featureType":"administrative.country","elementType":"labels.text.fill","stylers":[{"color":"#7d6e5b"}]},
  {"featureType":"administrative.locality","elementType":"labels.text.fill","stylers":[{"color":"#5d4f3e"}]},
  {"featureType":"administrative.neighborhood","elementType":"labels","stylers":[{"visibility":"off"}]},
  {"featureType":"poi","stylers":[{"visibility":"off"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#cfe3c1"},{"visibility":"on"}]},
  {"featureType":"poi.park","elementType":"labels.text.fill","stylers":[{"color":"#587a4f"},{"visibility":"on"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#ffffff"}]},
  {"featureType":"road","elementType":"labels.icon","stylers":[{"visibility":"off"}]},
  {"featureType":"road.arterial","elementType":"geometry","stylers":[{"color":"#fbf6ec"}]},
  {"featureType":"road.arterial","elementType":"labels.text.fill","stylers":[{"color":"#a08a72"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#ffe6c2"}]},
  {"featureType":"road.highway","elementType":"geometry.stroke","stylers":[{"color":"#f0d2a3"}]},
  {"featureType":"road.highway","elementType":"labels.text.fill","stylers":[{"color":"#9c7c54"}]},
  {"featureType":"road.local","elementType":"geometry","stylers":[{"color":"#ffffff"}]},
  {"featureType":"road.local","elementType":"labels.text.fill","stylers":[{"color":"#a08a72"}]},
  {"featureType":"transit","stylers":[{"visibility":"off"}]},
  {"featureType":"transit.station","elementType":"labels","stylers":[{"visibility":"off"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#bcdcf0"}]},
  {"featureType":"water","elementType":"labels.text.fill","stylers":[{"color":"#5d8db1"}]},
  {"featureType":"landscape.man_made","elementType":"geometry","stylers":[{"color":"#efe6d5"}]},
  {"featureType":"landscape.natural","elementType":"geometry","stylers":[{"color":"#ecdfc8"}]}
]
''';

const String mapStyleMidnight = r'''
[
  {"elementType":"geometry","stylers":[{"color":"#1a1f2e"}]},
  {"elementType":"labels.icon","stylers":[{"visibility":"off"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#9aa3b8"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#1a1f2e"}]},
  {"featureType":"administrative","elementType":"geometry","stylers":[{"visibility":"off"}]},
  {"featureType":"administrative.country","elementType":"labels.text.fill","stylers":[{"color":"#b3bccc"}]},
  {"featureType":"administrative.locality","elementType":"labels.text.fill","stylers":[{"color":"#c2cde0"}]},
  {"featureType":"administrative.neighborhood","elementType":"labels","stylers":[{"visibility":"off"}]},
  {"featureType":"poi","stylers":[{"visibility":"off"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#1f3a2c"},{"visibility":"on"}]},
  {"featureType":"poi.park","elementType":"labels.text.fill","stylers":[{"color":"#5a8c6c"},{"visibility":"on"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#26304a"}]},
  {"featureType":"road","elementType":"labels.icon","stylers":[{"visibility":"off"}]},
  {"featureType":"road.arterial","elementType":"geometry","stylers":[{"color":"#2c3654"}]},
  {"featureType":"road.arterial","elementType":"labels.text.fill","stylers":[{"color":"#7d8aa8"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#3a4470"}]},
  {"featureType":"road.highway","elementType":"geometry.stroke","stylers":[{"color":"#5562a0"}]},
  {"featureType":"road.highway","elementType":"labels.text.fill","stylers":[{"color":"#b9c2dc"}]},
  {"featureType":"road.local","elementType":"geometry","stylers":[{"color":"#252e47"}]},
  {"featureType":"road.local","elementType":"labels.text.fill","stylers":[{"color":"#6f7a96"}]},
  {"featureType":"transit","stylers":[{"visibility":"off"}]},
  {"featureType":"transit.station","elementType":"labels","stylers":[{"visibility":"off"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#0e1a36"}]},
  {"featureType":"water","elementType":"labels.text.fill","stylers":[{"color":"#5670a8"}]},
  {"featureType":"landscape.man_made","elementType":"geometry","stylers":[{"color":"#1f2638"}]},
  {"featureType":"landscape.natural","elementType":"geometry","stylers":[{"color":"#1a2336"}]}
]
''';

String mapStyleFor({required bool isDark}) =>
    isDark ? mapStyleMidnight : mapStyleLightPastel;
