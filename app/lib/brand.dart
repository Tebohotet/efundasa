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
  static const appIconAsset = 'assets/images/app_icon.png';
}

/// The eFundaSA wordmark (blue letters with the book and laptop), from the original logo512.png.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.height = 48});
  final double height;

  @override
  Widget build(BuildContext context) =>
      Image.asset(Brand.logoAsset, height: height, filterQuality: FilterQuality.medium, semanticLabel: 'eFundaSA');
}

/// The open book with a laptop, used on the sign-in screen.
class BrandIllustration extends StatelessWidget {
  const BrandIllustration({super.key, this.height = 140});
  final double height;

  @override
  Widget build(BuildContext context) =>
      Image.asset(Brand.illustrationAsset, height: height, fit: BoxFit.contain, excludeFromSemantics: true);
}
