import 'package:flutter/material.dart';

/// eFundaSA brand: colours taken from the original logo and website images.
class Brand {
  const Brand._();

  /// Logo blue.
  static const blue = Color(0xFF0094CB);

  /// Green from the book illustration.
  static const green = Color(0xFF008837);

  /// Logo text grey.
  static const grey = Color(0xFF565656);

  static const logoAsset = 'assets/images/logo.png';
  static const illustrationAsset = 'assets/images/book_laptop.png';
}

/// The eFundaSA logo. It has grey text on a transparent background, so in dark mode it sits on a
/// white rounded card to stay readable. The original file is small (171 x 37), so keep it near that size.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.height = 37});
  final double height;

  @override
  Widget build(BuildContext context) {
    final logo = Image.asset(Brand.logoAsset, height: height, filterQuality: FilterQuality.medium, semanticLabel: 'eFundaSA');
    if (Theme.of(context).brightness == Brightness.light) return logo;
    return DecoratedBox(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), child: logo),
    );
  }
}

/// The open book with a laptop, used on the sign-in screen.
class BrandIllustration extends StatelessWidget {
  const BrandIllustration({super.key, this.height = 140});
  final double height;

  @override
  Widget build(BuildContext context) =>
      Image.asset(Brand.illustrationAsset, height: height, fit: BoxFit.contain, excludeFromSemantics: true);
}
