import localFont from "next/font/local";

// Fixed-weight (static) files so Chrome's "Save as PDF" embeds real fonts.
// The Latin file has no Arabic letters and vice versa, so each script
// falls to its own font.
export const paperLatin = localFont({
  variable: "--font-paper-latin",
  display: "swap",
  // No automatic fallback font: next/font would add a local Arial before the
  // next family, and Arial has Arabic letters, so Cairo would never be used.
  adjustFontFallback: false,
  src: [
    { path: "../../node_modules/@fontsource/inter/files/inter-latin-400-normal.woff2", weight: "400", style: "normal" },
    { path: "../../node_modules/@fontsource/inter/files/inter-latin-500-normal.woff2", weight: "500", style: "normal" },
    { path: "../../node_modules/@fontsource/inter/files/inter-latin-600-normal.woff2", weight: "600", style: "normal" },
    { path: "../../node_modules/@fontsource/inter/files/inter-latin-700-normal.woff2", weight: "700", style: "normal" },
  ],
});

export const paperArabic = localFont({
  variable: "--font-paper-arabic",
  display: "swap",
  // No automatic fallback font: next/font would add a local Arial before the
  // next family, and Arial has Arabic letters, so Cairo would never be used.
  adjustFontFallback: false,
  src: [
    { path: "../../node_modules/@fontsource/cairo/files/cairo-arabic-400-normal.woff2", weight: "400", style: "normal" },
    { path: "../../node_modules/@fontsource/cairo/files/cairo-arabic-500-normal.woff2", weight: "500", style: "normal" },
    { path: "../../node_modules/@fontsource/cairo/files/cairo-arabic-600-normal.woff2", weight: "600", style: "normal" },
    { path: "../../node_modules/@fontsource/cairo/files/cairo-arabic-700-normal.woff2", weight: "700", style: "normal" },
  ],
});
