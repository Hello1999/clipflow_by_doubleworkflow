import 'package:flutter/material.dart';

enum ClipKind  { link, text, code, image, file }
enum DeviceType { laptop, phone, desktop, tablet }
enum NetType   { lan, relay }

class ClipItem {
  final ClipKind kind;
  final String main, source, time;
  final DeviceType sourceDevice;
  final NetType net;
  final bool pinned;
  const ClipItem({required this.kind, required this.main, required this.source,
    required this.sourceDevice, required this.time, required this.net, this.pinned = false});
}

class DeviceInfo {
  final String name, subtitle;
  final DeviceType type;
  final bool online, isSelf;
  const DeviceInfo({required this.name, required this.type, required this.subtitle,
    required this.online, this.isSelf = false});
}

class TransferItem {
  final String name, size, dest, speed, remaining;
  final double progress;
  final NetType net;
  const TransferItem({required this.name, required this.size, required this.dest,
    required this.progress, required this.speed, required this.remaining, required this.net});
}

const kClips = [
  ClipItem(kind: ClipKind.link,  main: 'github.com/clipflow/releases/tag/v1.0.0',
    source: 'MacBook', sourceDevice: DeviceType.laptop,  time: '2 分钟前', net: NetType.lan, pinned: true),
  ClipItem(kind: ClipKind.code,  main: 'git clone git@github.com:clipflow/clipflow.git',
    source: 'Office-PC', sourceDevice: DeviceType.desktop, time: '11:05', net: NetType.lan),
  ClipItem(kind: ClipKind.text,  main: '下午三点的发布评审改到 4F 会议室，记得带上变更日志。',
    source: 'iPhone', sourceDevice: DeviceType.phone,   time: '14:20', net: NetType.relay),
  ClipItem(kind: ClipKind.image, main: '截图 2026-06-10 21.42.png',
    source: 'iPad',   sourceDevice: DeviceType.tablet,  time: '昨天 · 1.8 MB', net: NetType.lan),
  ClipItem(kind: ClipKind.text,  main: 'yan.clip@proton.me · 验证码 482915',
    source: 'iPhone', sourceDevice: DeviceType.phone,   time: '昨天 18:03', net: NetType.relay),
];

const kDevices = [
  DeviceInfo(name: 'MacBook',   type: DeviceType.laptop,  subtitle: 'macOS 14 · LAN 直连',          online: true,  isSelf: true),
  DeviceInfo(name: 'iPhone',    type: DeviceType.phone,   subtitle: 'iOS 17 · Relay 中转',           online: true),
  DeviceInfo(name: 'Office-PC', type: DeviceType.desktop, subtitle: 'Windows 11 · LAN 直连',         online: true),
  DeviceInfo(name: 'iPad',      type: DeviceType.tablet,  subtitle: 'iPadOS · 上次活动 2 小时前',     online: false),
];

const kActiveTransfer = TransferItem(
  name: 'clipflow-redesign.sketch', size: '248 MB', dest: 'iPhone',
  progress: 0.68, speed: '12 MB/s', remaining: '剩 18 秒', net: NetType.lan,
);

IconData deviceIcon(DeviceType t) => switch (t) {
  DeviceType.laptop  => Icons.laptop_mac_outlined,
  DeviceType.phone   => Icons.phone_iphone_outlined,
  DeviceType.desktop => Icons.desktop_mac_outlined,
  DeviceType.tablet  => Icons.tablet_mac_outlined,
};

IconData clipIcon(ClipKind k) => switch (k) {
  ClipKind.link  => Icons.link_rounded,
  ClipKind.text  => Icons.short_text_rounded,
  ClipKind.code  => Icons.code_rounded,
  ClipKind.image => Icons.image_outlined,
  ClipKind.file  => Icons.insert_drive_file_outlined,
};

Color clipColor(ClipKind k, {required Color accent, required Color accentText,
    required Color violet, required Color indigo, required Color amber, required Color text2}) =>
  switch (k) {
    ClipKind.link  => accentText,
    ClipKind.text  => text2,
    ClipKind.code  => indigo,
    ClipKind.image => violet,
    ClipKind.file  => amber,
  };
