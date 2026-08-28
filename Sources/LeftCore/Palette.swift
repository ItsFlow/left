import AppKit

/// The dark language of the rendered dashboard-composer reference, read off
/// its live stylesheet during the redesign study. Kept as one table so the
/// overlay, the mark, and the icon all quote the same values.
public enum Palette {
  public static let background = hex(0x0A_0B_0A)
  public static let surface = hex(0x13_15_13)
  public static let card = hex(0x17_19_1A)
  public static let subtle = hex(0x1D_20_1D)
  public static let hover = hex(0x1F_22_1F)
  public static let divider = hex(0x23_26_23)
  public static let border = hex(0x2B_2E_2B)
  public static let controlBorder = hex(0x3A_3D_3A)

  public static let primary = hex(0xF4_F5_F4)
  public static let secondary = hex(0xD2_D4_D2)
  /// Nudged up from `0x7C7E7C`, which measured 4.48:1 on the surface and so
  /// missed WCAG AA by a hair at the small sizes the dense grid uses.
  /// `PaletteTests` holds the whole table to 4.5:1.
  public static let muted = hex(0x87_89_87)

  public static let accent = hex(0x43_B3_91)
  public static let accentBackground = hex(0x10_23_1D)
  public static let watch = hex(0xD0_8A_2C)
  public static let watchBackground = hex(0x2A_20_10)
  public static let critical = hex(0xE5_67_5B)
  public static let criticalBackground = hex(0x2A_15_12)

  /// The rail track and its monochrome fill. Data is never coloured; only
  /// state is.
  public static let railTrack = hex(0x2B_2E_2B)
  public static let railFill = hex(0xC8_CB_C8)

  public static let iconTop = hex(0x1C_1F_1C)
  public static let iconBottom = hex(0x0D_0F_0D)

  public static func tint(for tone: PopoverLayout.Tone) -> NSColor {
    switch tone {
    case .neutral:
      return railFill
    case .watch:
      return watch
    case .critical:
      return critical
    }
  }

  private static func hex(_ value: Int) -> NSColor {
    NSColor(
      srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
      green: CGFloat((value >> 8) & 0xFF) / 255,
      blue: CGFloat(value & 0xFF) / 255,
      alpha: 1
    )
  }
}
