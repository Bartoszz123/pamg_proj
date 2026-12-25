// import 'dart:convert';
// import 'dart:io';

// import 'package:flutter/material.dart';
// import 'package:flutter_map/flutter_map.dart';

// const Color kMainGreen = Color(0xFF2C5E3B);
// const Color kLightGreen = Color(0xFFE3F1E5);

// // Wpisz dokładnie applicationId z android/app/build.gradle(.kts)
// const String kUserAgentPackage = 'com.example.pamg_proj';

// const String kBdotWmsUrl =
//     'https://mapy.geoportal.gov.pl/wss/service/pub/guest/kompozycja_BDOT10k_WMS/MapServer/WMSServer';

// const String kOrtoWmsUrl =
//     'https://mapy.geoportal.gov.pl/wss/service/PZGIK/ORTO/WMS/StandardResolution?';

// // Nazwa warstwy BDOT10k. Zostaw pusty tekst, a aplikacja sama odczyta nazwę
// // z dokumentu GetCapabilities usługi. Jeśli podkład będzie pusty, wpisz tu
// // nazwę warstwy (<Name>) odczytaną z GetCapabilities (np. w QGIS).
// const String kBdotLayerOverride = '';

// enum BaseMap { bdot, osm, orto }

// String baseMapName(BaseMap b) {
//   switch (b) {
//     case BaseMap.bdot:
//       return 'BDOT10k (WMS)';
//     case BaseMap.osm:
//       return 'OpenStreetMap';
//     case BaseMap.orto:
//       return 'Ortofotomapa (WMS)';
//   }
// }

// // Odczytuje nazwę głównej warstwy z GetCapabilities usługi BDOT10k.
// // Zwraca null, gdy się nie uda (brak internetu, zmiana usługi).
// Future<String?> fetchBdotLayerName() async {
//   if (kBdotLayerOverride.isNotEmpty) return kBdotLayerOverride;

//   final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
//   try {
//     final request = await client.getUrl(Uri.parse(
//         '$kBdotWmsUrl?SERVICE=WMS&VERSION=1.3.0&REQUEST=GetCapabilities'));
//     final response = await request.close();
//     if (response.statusCode != 200) return null;

//     final xml = await response.transform(utf8.decoder).join();
//     final capIndex = xml.indexOf('<Capability');
//     if (capIndex < 0) return null;
//     final layerIndex = xml.indexOf('<Layer', capIndex);
//     if (layerIndex < 0) return null;

//     final match = RegExp(r'<Name>\s*([^<]+?)\s*</Name>')
//         .firstMatch(xml.substring(layerIndex));
//     return match?.group(1);
//   } catch (_) {
//     return null;
//   } finally {
//     client.close();
//   }
// }

// // Gdy BDOT10k nie jest jeszcze gotowy (ładowanie / błąd), pokazujemy OSM.
// bool _usesOsm(BaseMap baseMap, String? bdotLayer) =>
//     baseMap == BaseMap.osm || (baseMap == BaseMap.bdot && bdotLayer == null);

// TileLayer buildBaseLayer(BaseMap baseMap, String? bdotLayer) {
//   final key = ValueKey('${baseMap.name}-${bdotLayer ?? 'none'}');

//   if (_usesOsm(baseMap, bdotLayer)) {
//     return TileLayer(
//       key: key,
//       urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
//       userAgentPackageName: kUserAgentPackage,
//       maxZoom: 19,
//     );
//   }

//   if (baseMap == BaseMap.orto) {
//     return TileLayer(
//       key: key,
//       wmsOptions: WMSTileLayerOptions(
//         baseUrl: kOrtoWmsUrl,
//         layers: const ['Raster'],
//         format: 'image/jpeg',
//         transparent: false,
//         version: '1.3.0',
//       ),
//       userAgentPackageName: kUserAgentPackage,
//       maxZoom: 19,
//     );
//   }

//   return TileLayer(
//     key: key,
//     wmsOptions: WMSTileLayerOptions(
//       baseUrl: '$kBdotWmsUrl?',
//       layers: [bdotLayer!],
//       format: 'image/png',
//       transparent: false,
//       version: '1.3.0',
//     ),
//     userAgentPackageName: kUserAgentPackage,
//     maxZoom: 19,
//   );
// }

// TextSourceAttribution baseMapAttribution(BaseMap baseMap, String? bdotLayer) {
//   if (_usesOsm(baseMap, bdotLayer)) {
//     return const TextSourceAttribution('© OpenStreetMap contributors');
//   }
//   if (baseMap == BaseMap.orto) {
//     return const TextSourceAttribution('geoportal.gov.pl (ortofotomapa)');
//   }
//   return const TextSourceAttribution('geoportal.gov.pl (BDOT10k)');
// }

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

const Color kMainGreen = Color(0xFF2C5E3B);
const Color kLightGreen = Color(0xFFE3F1E5);
const String kUserAgentPackage = 'com.example.pamg_proj';

const String kBdotWmsUrl =
    'https://mapy.geoportal.gov.pl/wss/service/pub/guest/kompozycja_BDOT10k_WMS/MapServer/WMSServer';
const String kOrtoWmsUrl =
    'https://mapy.geoportal.gov.pl/wss/service/PZGIK/ORTO/WMS/StandardResolution';

// Jeśli znasz dokładną nazwę warstwy <Name> z GetCapabilities (np. z QGIS),
// wpisz ją tutaj — aplikacja pominie wtedy wolne pobieranie XML przy starcie.
const String kBdotLayerOverride = '';

enum BaseMap { bdot, osm, orto }

String baseMapName(BaseMap b) => switch (b) {
      BaseMap.bdot => 'BDOT10k',
      BaseMap.osm => 'OpenStreetMap',
      BaseMap.orto => 'Ortofotomapa',
    };

Future<String?> fetchBdotLayerName() async {
  if (kBdotLayerOverride.isNotEmpty) return kBdotLayerOverride;

  final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    final request = await client.getUrl(Uri.parse(
        '$kBdotWmsUrl?SERVICE=WMS&VERSION=1.3.0&REQUEST=GetCapabilities'));
    final response = await request.close();
    if (response.statusCode != 200) return null;

    final xml = await response.transform(utf8.decoder).join();
    final capIndex = xml.indexOf('<Capability');
    if (capIndex < 0) return null;
    final layerIndex = xml.indexOf('<Layer', capIndex);
    if (layerIndex < 0) return null;

    return RegExp(r'<Name>\s*([^<]+?)\s*</Name>')
        .firstMatch(xml.substring(layerIndex))
        ?.group(1);
  } catch (_) {
    return null;
  } finally {
    client.close();
  }
}

bool _usesOsm(BaseMap baseMap, String? bdotLayer) =>
    baseMap == BaseMap.osm || (baseMap == BaseMap.bdot && bdotLayer == null);

TileLayer buildBaseLayer(BaseMap baseMap, String? bdotLayer) {
  final key = ValueKey('${baseMap.name}-${bdotLayer ?? 'none'}');

  if (_usesOsm(baseMap, bdotLayer)) {
    return TileLayer(
      key: key,
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: kUserAgentPackage,
      maxZoom: 19,
    );
  }

  if (baseMap == BaseMap.orto) {
    return TileLayer(
      key: key,
      wmsOptions: WMSTileLayerOptions(
        baseUrl: kOrtoWmsUrl,
        layers: const ['Raster'],
        format: 'image/jpeg',
        transparent: false,
        version: '1.3.0',
      ),
      userAgentPackageName: kUserAgentPackage,
      maxZoom: 19,
    );
  }

  return TileLayer(
    key: key,
    wmsOptions: WMSTileLayerOptions(
      baseUrl: kBdotWmsUrl,
      layers: [bdotLayer!],
      format: 'image/png',
      transparent: false,
      version: '1.3.0',
    ),
    userAgentPackageName: kUserAgentPackage,
    maxZoom: 18,
  );
}

TextSourceAttribution baseMapAttribution(BaseMap baseMap, String? bdotLayer) {
  if (_usesOsm(baseMap, bdotLayer)) {
    return const TextSourceAttribution('© OpenStreetMap contributors');
  }
  return TextSourceAttribution(
    baseMap == BaseMap.orto
        ? 'geoportal.gov.pl (ortofotomapa)'
        : 'geoportal.gov.pl (BDOT10k)',
  );
}
