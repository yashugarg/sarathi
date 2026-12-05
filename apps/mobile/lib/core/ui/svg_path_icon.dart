import 'package:material_ui/material_ui.dart';

/// A stroked icon drawn from SVG path data on a 24x24 grid, so screens match the design's
/// own icons exactly. Supports M L H V C A Z (absolute and relative).
class SvgPathIcon extends StatelessWidget {
  const SvgPathIcon(this.paths,
      {super.key, required this.size, required this.color, this.strokeWidth = 2});
  final List<String> paths;
  final double size;
  final Color color;
  final double strokeWidth;

  /// Design icon set (Crop doctor screens).
  static const leaf = ['M5 19c0-8 5-13 14-14-1 9-6 14-14 14z', 'M5 19l7-7'];
  static const camera = ['M4 8h3l2-3h6l2 3h3v11H4z', 'M8.5 13a3.5 3.5 0 1 0 7 0a3.5 3.5 0 1 0 -7 0'];
  static const phone = [
    'M5 4h4l2 5-3 2a11 11 0 0 0 5 5l2-3 5 2v4a2 2 0 0 1-2 2A16 16 0 0 1 3 6a2 2 0 0 1 2-2'
  ];
  static const back = ['M15 5l-7 7 7 7'];
  static const speaker = ['M4 10v4h4l5 4V6L8 10z', 'M17 9a4 4 0 0 1 0 6'];

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: CustomPaint(
          size: Size.square(size),
          painter: _SvgPathPainter(paths, color, strokeWidth),
        ),
      );
}

class _SvgPathPainter extends CustomPainter {
  _SvgPathPainter(this.paths, this.color, this.strokeWidth);
  final List<String> paths;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final d in paths) {
      canvas.drawPath(parseSvgPath(d), paint);
    }
  }

  @override
  bool shouldRepaint(_SvgPathPainter old) =>
      old.paths != paths || old.color != color || old.strokeWidth != strokeWidth;
}

/// Parses the subset of SVG path syntax the design icons use.
Path parseSvgPath(String d) {
  final tokens = RegExp(r'[MmLlHhVvCcAaZz]|-?\d*\.?\d+(?:e-?\d+)?').allMatches(d).map((m) => m[0]!).toList();
  final path = Path();
  var i = 0;
  var x = 0.0, y = 0.0, sx = 0.0, sy = 0.0;
  var cmd = 'M';
  double n() => double.parse(tokens[i++]);
  bool isCmd(String t) => RegExp(r'^[A-Za-z]$').hasMatch(t);
  while (i < tokens.length) {
    if (isCmd(tokens[i])) cmd = tokens[i++];
    final rel = cmd == cmd.toLowerCase();
    switch (cmd.toUpperCase()) {
      case 'M':
        final nx = n(), ny = n();
        x = rel ? x + nx : nx;
        y = rel ? y + ny : ny;
        sx = x;
        sy = y;
        path.moveTo(x, y);
        cmd = rel ? 'l' : 'L';
      case 'L':
        final nx = n(), ny = n();
        x = rel ? x + nx : nx;
        y = rel ? y + ny : ny;
        path.lineTo(x, y);
      case 'H':
        final nx = n();
        x = rel ? x + nx : nx;
        path.lineTo(x, y);
      case 'V':
        final ny = n();
        y = rel ? y + ny : ny;
        path.lineTo(x, y);
      case 'C':
        final v = [for (var k = 0; k < 6; k++) n()];
        final ox = rel ? x : 0.0, oy = rel ? y : 0.0;
        path.cubicTo(ox + v[0], oy + v[1], ox + v[2], oy + v[3], ox + v[4], oy + v[5]);
        x = ox + v[4];
        y = oy + v[5];
      case 'A':
        final rx = n(), ry = n();
        n(); // x-axis rotation: unused by the design icons
        final large = n() != 0, sweep = n() != 0;
        final nx = n(), ny = n();
        x = rel ? x + nx : nx;
        y = rel ? y + ny : ny;
        path.arcToPoint(Offset(x, y),
            radius: Radius.elliptical(rx, ry), largeArc: large, clockwise: sweep);
      case 'Z':
        path.close();
        x = sx;
        y = sy;
    }
  }
  return path;
}
