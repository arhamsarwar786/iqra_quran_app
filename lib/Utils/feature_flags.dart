/// App feature switches — flip these to show/hide unfinished or gated features.
class FeatureFlags {
  FeatureFlags._();

  /// IQRA QARI / Learn Tajweed (home banner, reader bar, ayah sheet).
  /// Set to `true` when ready to ship the AI tutor again.
  static const bool enableLearnQuran = false;
}
