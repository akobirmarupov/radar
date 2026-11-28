import 'package:flutter/material.dart';

import '../../core/l10n.dart';

/// 3 slayd: ilova nima qiladi, maxfiylik, ruxsatlar (TZ 7.1) + prominent disclosure.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _page = PageController();
  int _i = 0;

  static const _slides = [
    (Icons.map_outlined, 'onb1_title', 'onb1_body'),
    (Icons.verified_user_outlined, 'onb2_title', 'onb2_body'),
    (Icons.my_location, 'onb3_title', 'onb3_body'),
  ];

  @override
  Widget build(BuildContext context) {
    final last = _i == _slides.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: PageView.builder(
              controller: _page,
              itemCount: _slides.length,
              onPageChanged: (i) => setState(() => _i = i),
              itemBuilder: (_, i) {
                final s = _slides[i];
                return Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(s.$1, size: 120, color: Theme.of(context).colorScheme.primary),
                    const SizedBox(height: 32),
                    Text(tr(s.$2), textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 16),
                    Text(tr(s.$3), textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
                  ]),
                );
              },
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < _slides.length; i++)
              Container(
                margin: const EdgeInsets.all(4),
                width: i == _i ? 20 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: i == _i ? Theme.of(context).colorScheme.primary : Colors.grey.shade400,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.all(24),
            child: FilledButton(
              onPressed: () {
                if (last) {
                  widget.onDone();
                } else {
                  _page.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
                }
              },
              child: Text(last ? tr('start') : tr('next')),
            ),
          ),
        ]),
      ),
    );
  }
}
