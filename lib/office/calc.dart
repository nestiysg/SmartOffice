// Calculation boxes: a sum typed on a page ("4.2 × 3.5 + 2") with its answer.
// Saved as an ordinary text box ("Floor: 4.2 × 3.5 + 2 = 16.7") so the website
// shows it too; `calc` keeps the label and sum so the app can edit it again.

import 'dart:math' as math;

import 'office_doc.dart';
import 'page_layout.dart';

/// Works out [expr]: + − × ÷ (also * / x), ^, %, brackets, √ / sqrt and π.
/// Returns null if it isn't a sum it can read.
double? evaluate(String expr) {
  final p = _Parser(expr.replaceAll(',', '').replaceAll('−', '-').replaceAll('×', '*').replaceAll('÷', '/').toLowerCase());
  try {
    final v = p.sum();
    p.space();
    if (p.i != p.s.length || v.isNaN || v.isInfinite) return null;
    return v;
  } on FormatException {
    return null;
  }
}

class _Parser {
  _Parser(this.s);
  final String s;
  int i = 0;

  void space() {
    while (i < s.length && s[i] == ' ') {
      i++;
    }
  }

  bool eat(String c) {
    space();
    if (s.startsWith(c, i)) {
      i += c.length;
      return true;
    }
    return false;
  }

  double sum() {
    var v = product();
    while (true) {
      if (eat('+')) {
        v += product();
      } else if (eat('-')) {
        v -= product();
      } else {
        return v;
      }
    }
  }

  double product() {
    var v = power();
    while (true) {
      if (eat('*') || eat('x')) {
        v *= power();
      } else if (eat('/')) {
        v /= power();
      } else {
        space();
        // "2(3+4)" and "2π" mean multiply
        if (i < s.length && (s[i] == '(' || s[i] == 'π' || s.startsWith('pi', i) || s[i] == '√' || s.startsWith('sqrt', i))) {
          v *= power();
        } else {
          return v;
        }
      }
    }
  }

  double power() {
    final b = unary();
    if (eat('^')) return math.pow(b, power()).toDouble();
    return b;
  }

  double unary() {
    if (eat('-')) return -unary();
    if (eat('+')) return unary();
    var v = atom();
    while (eat('%')) {
      v /= 100;
    }
    return v;
  }

  double atom() {
    space();
    if (eat('(')) {
      final v = sum();
      if (!eat(')')) throw const FormatException('bracket');
      return v;
    }
    if (eat('√') || eat('sqrt')) return math.sqrt(atom());
    if (eat('π') || eat('pi')) return math.pi;
    final start = i;
    while (i < s.length && RegExp(r'[0-9.]').hasMatch(s[i])) {
      i++;
    }
    final v = double.tryParse(s.substring(start, i));
    if (v == null) throw const FormatException('number');
    return v;
  }
}

/// 16.7, 12, 0.3333, 1250000 (no long tails of decimals).
String formatNumber(double v) {
  if (v == v.roundToDouble() && v.abs() < 1e15) return v.toInt().toString();
  var t = v.toStringAsFixed(4);
  t = t.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  return t;
}

/// The text shown on the page for a calculation.
String calcText(String label, String expr) {
  final v = evaluate(expr);
  final sum = '${expr.trim()} = ${v == null ? '?' : formatNumber(v)}';
  return label.trim().isEmpty ? sum : '${label.trim()}: $sum';
}

/// A new calculation box in the style of the item.
Map<String, dynamic> newCalcBox(String kind, String label, String expr) {
  final g = LineGeom.of(kind);
  final x = kind == 'minutes' ? kMarginX : g.x0 - kTextPad;
  final o = <String, dynamic>{
    'id': newId('text'),
    'type': 'text',
    'x': x,
    'y': 0.0,
    'w': 360.0,
    'h': 0,
    'text': calcText(label, expr),
    'fontSize': kind == 'note' ? 18 : 16,
    'color': '#2f3a68',
    'bold': true,
    'bg': '#EEEBFD',
    'calc': {'label': label.trim(), 'expr': expr.trim()},
  };
  o['h'] = textLayout(o).h;
  return o;
}

void updateCalcBox(Map<String, dynamic> o, String label, String expr) {
  o['calc'] = {'label': label.trim(), 'expr': expr.trim()};
  o['text'] = calcText(label, expr);
  o['h'] = textLayout(o).h;
}

/// Numbers from the measurements on a page ("4.20 m", "12.5 m²"), to use in a sum.
List<({String label, String value})> measurementsOn(Map<String, dynamic> page) => [
  for (final o in pageObjects(page))
    if ((o['type'] == 'dimension' || o['type'] == 'area') && RegExp(r'[0-9.]+').hasMatch(strOf(o['label'])))
      (label: strOf(o['label']), value: RegExp(r'[0-9.]+').firstMatch(strOf(o['label']))!.group(0)!),
];
