import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '/types/courses.dart';

/// 亲情课表文本码：紧凑二进制编码 + 字符串去重 + Raw Deflate + 无填充 base64Url，
/// 形如 `BKNKC2:<code>`（同时兼容旧版 `BKNKC1:` gzip+JSON 格式）。
/// 文本码供用户在微信等渠道互相发送，不经过服务器。
class FamilyCurriculumCodec {
  /// 当前版本前缀（紧凑二进制格式）
  static const String prefix = 'BKNKC2:';

  /// 旧版前缀（gzip + JSON，仅保留解码兼容）
  static const String _legacyPrefix = 'BKNKC1:';

  static const int _flagIsCustom = 1 << 0;
  static const int _flagColorId = 1 << 1;
  static const int _flagPeriodName = 1 << 2;
  static const int _flagCustomWeeksText = 1 << 3;
  static const int _flagExtraWeeks = 1 << 4;

  static final ZLibEncoder _deflateEncoder = ZLibEncoder(raw: true, level: 9);
  static final ZLibDecoder _deflateDecoder = ZLibDecoder(raw: true);

  static String encode(FamilyCurriculum curriculum) {
    final payload = _encodeV2Binary(curriculum);
    final compressed = _deflateEncoder.convert(payload);
    final encoded = base64Url.encode(compressed).replaceAll('=', '');
    return '$prefix$encoded';
  }

  /// 解析文本码；输入无效时抛 [FormatException]，其 message 可直接展示给用户。
  static FamilyCurriculum decode(String raw) {
    final text = raw.replaceAll(RegExp(r'\s+'), '');
    if (text.isEmpty) throw const FormatException('请先粘贴对方发来的课表文本码');

    final FamilyCurriculum data;
    if (text.startsWith(prefix)) {
      data = _decodeV2(text.substring(prefix.length));
    } else if (text.startsWith(_legacyPrefix)) {
      data = _decodeV1(text.substring(_legacyPrefix.length));
    } else {
      throw const FormatException('这不是一段有效的课表文本码');
    }

    if (data.classes.isEmpty && data.periods.isEmpty) {
      throw const FormatException('这段文本码里没有课表内容');
    }
    return data;
  }

  static Uint8List _encodeV2Binary(FamilyCurriculum curriculum) {
    final pool = _StringPool();

    // 预登记所有字符串，保证字符串池位于文件头
    final nameIdx = pool.intern(curriculum.name);
    final termYearIdx = pool.intern(curriculum.term.year);

    final periodRecords = <({
      int majorId,
      int minorId,
      int majorNameIdx,
      int minorNameIdx,
      String? majorStartTime,
      String? majorEndTime,
      String minorStartTime,
      String minorEndTime,
    })>[];
    for (final p in curriculum.periods) {
      periodRecords.add((
        majorId: p.majorId,
        minorId: p.minorId,
        majorNameIdx: pool.intern(p.majorName),
        minorNameIdx: pool.intern(p.minorName),
        majorStartTime: _internIfCustomTime(p.majorStartTime, pool),
        majorEndTime: _internIfCustomTime(p.majorEndTime, pool),
        minorStartTime: p.minorStartTime,
        minorEndTime: p.minorEndTime,
      ));
      _internIfCustomTime(p.minorStartTime, pool);
      _internIfCustomTime(p.minorEndTime, pool);
    }

    final classRecords = <({
      int flags,
      int day,
      int period,
      int mask,
      List<int> extraWeeks,
      int classNameIdx,
      int teacherNameIdx,
      int locationNameIdx,
      int periodNameIdx,
      int weeksTextIdx,
      int colorId,
    })>[];
    for (final c in curriculum.classes) {
      var mask = 0;
      final extraWeeks = <int>[];
      for (final w in c.weeks) {
        if (w >= 1 && w <= 30) {
          mask |= 1 << (w - 1);
        } else if (w >= 0) {
          extraWeeks.add(w);
        }
      }

      final reconstructedWeeks = <int>[
        for (var i = 0; i < 30; i++)
          if ((mask & (1 << i)) != 0) i + 1,
        ...extraWeeks,
      ];
      final defaultWeeksText = _formatWeeks(reconstructedWeeks);
      final hasCustomWeeksText = c.weeksText != defaultWeeksText;

      var flags = 0;
      if (c.isCustom) flags |= _flagIsCustom;
      if (c.colorId != null && c.colorId! >= 0) flags |= _flagColorId;
      if (c.periodName.isNotEmpty) flags |= _flagPeriodName;
      if (hasCustomWeeksText) flags |= _flagCustomWeeksText;
      if (extraWeeks.isNotEmpty) flags |= _flagExtraWeeks;

      classRecords.add((
        flags: flags,
        day: c.day < 0 ? 0 : c.day,
        period: c.period < 0 ? 0 : c.period,
        mask: mask,
        extraWeeks: extraWeeks,
        classNameIdx: pool.intern(c.className),
        teacherNameIdx: pool.intern(c.teacherName),
        locationNameIdx: pool.intern(c.locationName),
        periodNameIdx:
            c.periodName.isNotEmpty ? pool.intern(c.periodName) : 0,
        weeksTextIdx: hasCustomWeeksText ? pool.intern(c.weeksText) : 0,
        colorId: c.colorId ?? 0,
      ));
    }

    final w = _ByteWriter();

    // 1. 字符串常量池
    w.writeVarUint(pool.strings.length);
    for (final s in pool.strings) {
      final bytes = utf8.encode(s);
      w.writeVarUint(bytes.length);
      w.writeBytes(bytes);
    }

    // 2. 元信息
    w.writeVarUint(nameIdx);
    w.writeVarUint(termYearIdx);
    w.writeVarUint(curriculum.term.season < 0 ? 0 : curriculum.term.season);

    // 3. 节次列表
    w.writeVarUint(periodRecords.length);
    for (final p in periodRecords) {
      w.writeVarUint(p.majorId < 0 ? 0 : p.majorId);
      w.writeVarUint(p.minorId < 0 ? 0 : p.minorId);
      w.writeVarUint(p.majorNameIdx);
      w.writeVarUint(p.minorNameIdx);
      w.writeTime(p.majorStartTime, pool.intern);
      w.writeTime(p.majorEndTime, pool.intern);
      w.writeTime(p.minorStartTime, pool.intern);
      w.writeTime(p.minorEndTime, pool.intern);
    }

    // 4. 课程列表
    w.writeVarUint(classRecords.length);
    for (final c in classRecords) {
      w.writeByte(c.flags);
      w.writeVarUint(c.day);
      w.writeVarUint(c.period);
      w.writeVarUint(c.mask);
      if ((c.flags & _flagExtraWeeks) != 0) {
        w.writeVarUint(c.extraWeeks.length);
        for (final wk in c.extraWeeks) {
          w.writeVarUint(wk);
        }
      }
      w.writeVarUint(c.classNameIdx);
      w.writeVarUint(c.teacherNameIdx);
      w.writeVarUint(c.locationNameIdx);
      if ((c.flags & _flagPeriodName) != 0) {
        w.writeVarUint(c.periodNameIdx);
      }
      if ((c.flags & _flagCustomWeeksText) != 0) {
        w.writeVarUint(c.weeksTextIdx);
      }
      if ((c.flags & _flagColorId) != 0) {
        w.writeVarUint(c.colorId);
      }
    }

    return w.toBytes();
  }

  static FamilyCurriculum _decodeV2(String body) {
    final Uint8List rawBytes;
    try {
      final packed = _decodeBase64UrlUnpadded(body);
      rawBytes = Uint8List.fromList(_deflateDecoder.convert(packed));
    } catch (_) {
      throw const FormatException('文本码已损坏，请确认复制完整');
    }

    try {
      final r = _ByteReader(rawBytes);

      final poolCount = r.readVarUint();
      final pool = <String>[
        for (var i = 0; i < poolCount; i++)
          utf8.decode(r.readBytes(r.readVarUint())),
      ];

      final name = r.readPoolString(pool);
      final termYear = r.readPoolString(pool);
      final termSeason = r.readVarUint();
      final term = TermInfo(year: termYear, season: termSeason);

      final periodCount = r.readVarUint();
      final periods = <ClassPeriod>[];
      for (var i = 0; i < periodCount; i++) {
        final majorId = r.readVarUint();
        final minorId = r.readVarUint();
        final majorName = r.readPoolString(pool);
        final minorName = r.readPoolString(pool);
        final majorStartTime = r.readTime(pool);
        final majorEndTime = r.readTime(pool);
        final minorStartTime = r.readTime(pool) ?? '';
        final minorEndTime = r.readTime(pool) ?? '';
        periods.add(
          ClassPeriod(
            termYear: termYear,
            termSeason: termSeason,
            majorId: majorId,
            minorId: minorId,
            majorName: majorName,
            minorName: minorName,
            majorStartTime: majorStartTime,
            majorEndTime: majorEndTime,
            minorStartTime: minorStartTime,
            minorEndTime: minorEndTime,
          ),
        );
      }

      final classCount = r.readVarUint();
      final classes = <ClassItem>[];
      for (var i = 0; i < classCount; i++) {
        final flags = r.readByte();
        final day = r.readVarUint();
        final period = r.readVarUint();
        final mask = r.readVarUint();
        final weeks = <int>[
          for (var bit = 0; bit < 30; bit++)
            if ((mask & (1 << bit)) != 0) bit + 1,
        ];
        if ((flags & _flagExtraWeeks) != 0) {
          final extraCount = r.readVarUint();
          for (var j = 0; j < extraCount; j++) {
            weeks.add(r.readVarUint());
          }
        }
        final className = r.readPoolString(pool);
        final teacherName = r.readPoolString(pool);
        final locationName = r.readPoolString(pool);
        final periodName = (flags & _flagPeriodName) != 0
            ? r.readPoolString(pool)
            : '';
        final weeksText = (flags & _flagCustomWeeksText) != 0
            ? r.readPoolString(pool)
            : _formatWeeks(weeks);
        final colorId = (flags & _flagColorId) != 0 ? r.readVarUint() : null;

        classes.add(
          ClassItem(
            day: day,
            period: period,
            weeks: weeks,
            weeksText: weeksText,
            className: className,
            teacherName: teacherName,
            locationName: locationName,
            periodName: periodName,
            colorId: colorId,
            isCustom: (flags & _flagIsCustom) != 0,
          ),
        );
      }

      if (!r.isAtEnd) {
        throw const FormatException('文本码内容无法识别');
      }

      return FamilyCurriculum(
        id: '',
        name: name,
        term: term,
        classes: classes,
        periods: periods,
      );
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('文本码内容无法识别');
    }
  }

  static FamilyCurriculum _decodeV1(String body) {
    dynamic json;
    try {
      final packed = base64Url.decode(body);
      json = jsonDecode(utf8.decode(gzip.decode(packed)));
    } catch (_) {
      throw const FormatException('文本码已损坏，请确认复制完整');
    }
    if (json is! Map) throw const FormatException('文本码内容无法识别');

    try {
      return FamilyCurriculum.fromJson(json.cast<String, dynamic>());
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('文本码内容无法识别');
    }
  }

  static Uint8List _decodeBase64UrlUnpadded(String input) {
    final remainder = input.length % 4;
    final padded = remainder == 0 ? input : '$input${'=' * (4 - remainder)}';
    return base64Url.decode(padded);
  }

  static String? _internIfCustomTime(String? value, _StringPool pool) {
    if (value != null && value.isNotEmpty && _parseHhMm(value) == null) {
      pool.intern(value);
    }
    return value;
  }

  static int? _parseHhMm(String value) {
    if (value.length != 5 || value[2] != ':') return null;
    final h = int.tryParse(value.substring(0, 2));
    final m = int.tryParse(value.substring(3, 5));
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
      return null;
    }
    return h * 60 + m;
  }

  static String _formatWeeks(List<int> weeks) {
    if (weeks.isEmpty) return '';
    final buffer = StringBuffer();
    var start = weeks.first;
    var end = weeks.first;
    for (var i = 1; i < weeks.length; i++) {
      if (weeks[i] == end + 1) {
        end = weeks[i];
      } else {
        if (buffer.isNotEmpty) buffer.write(',');
        buffer.write(start == end ? '$start' : '$start-$end');
        start = weeks[i];
        end = weeks[i];
      }
    }
    if (buffer.isNotEmpty) buffer.write(',');
    buffer.write(start == end ? '$start' : '$start-$end');
    return '$buffer周';
  }
}

class _StringPool {
  final List<String> strings = [];
  final Map<String, int> _index = {};

  /// 空字符串固定为 0；非空字符串从 1 开始编号
  int intern(String value) {
    if (value.isEmpty) return 0;
    return _index.putIfAbsent(value, () {
      strings.add(value);
      return strings.length;
    });
  }
}

class _ByteWriter {
  final BytesBuilder _buf = BytesBuilder(copy: false);

  void writeByte(int value) => _buf.addByte(value & 0xFF);

  void writeBytes(List<int> bytes) => _buf.add(bytes);

  void writeVarUint(int value) {
    var v = value;
    while (v >= 0x80) {
      _buf.addByte((v & 0x7F) | 0x80);
      v >>= 7;
    }
    _buf.addByte(v);
  }

  void writeTime(String? value, int Function(String) intern) {
    if (value == null || value.isEmpty) {
      writeVarUint(0);
      return;
    }
    final mins = FamilyCurriculumCodec._parseHhMm(value);
    if (mins != null) {
      writeVarUint(mins + 1);
      return;
    }
    writeVarUint(1441);
    writeVarUint(intern(value));
  }

  Uint8List toBytes() => _buf.toBytes();
}

class _ByteReader {
  final Uint8List _bytes;
  int _offset = 0;

  _ByteReader(this._bytes);

  bool get isAtEnd => _offset == _bytes.length;

  int readByte() {
    if (_offset >= _bytes.length) {
      throw const FormatException('文本码内容无法识别');
    }
    return _bytes[_offset++];
  }

  Uint8List readBytes(int length) {
    if (length < 0 || _offset + length > _bytes.length) {
      throw const FormatException('文本码内容无法识别');
    }
    final slice = Uint8List.sublistView(_bytes, _offset, _offset + length);
    _offset += length;
    return slice;
  }

  int readVarUint() {
    var result = 0;
    var shift = 0;
    for (var i = 0; i < 6; i++) {
      final b = readByte();
      result |= (b & 0x7F) << shift;
      if ((b & 0x80) == 0) return result;
      shift += 7;
    }
    throw const FormatException('文本码内容无法识别');
  }

  String readPoolString(List<String> pool) {
    final idx = readVarUint();
    if (idx == 0) return '';
    if (idx > pool.length) {
      throw const FormatException('文本码内容无法识别');
    }
    return pool[idx - 1];
  }

  String? readTime(List<String> pool) {
    final code = readVarUint();
    if (code == 0) return null;
    if (code <= 1440) {
      final mins = code - 1;
      final h = (mins ~/ 60).toString().padLeft(2, '0');
      final m = (mins % 60).toString().padLeft(2, '0');
      return '$h:$m';
    }
    if (code == 1441) return readPoolString(pool);
    throw const FormatException('文本码内容无法识别');
  }
}
