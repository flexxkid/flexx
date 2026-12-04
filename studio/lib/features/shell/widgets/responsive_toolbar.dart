import 'package:flutter/material.dart';

class ResponsiveToolbar extends StatefulWidget {
  final List<Widget> actions;
  final List<Widget> trailing;

  const ResponsiveToolbar({
    super.key,
    required this.actions,
    this.trailing = const [],
  });

  @override
  State<ResponsiveToolbar> createState() => _ResponsiveToolbarState();
}

class _ResponsiveToolbarState extends State<ResponsiveToolbar> {
  final ScrollController _controller = ScrollController();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Row(
          children: [
            Expanded(
              child: Scrollbar(
                controller: _controller,
                thumbVisibility: false,
                child: SingleChildScrollView(
                  controller: _controller,
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: widget.actions,
                  ),
                ),
              ),
            ),
            if (widget.trailing.isNotEmpty) ...[
              const VerticalDivider(width: 12, indent: 8, endIndent: 8),
              ...widget.trailing,
            ],
          ],
        );
      },
    );
  }

  @override
  void dispose() {
    _controller.dispose();

    super.dispose();
  }
}
