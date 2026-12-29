/* Draws the letters of the boot menu: cc font.c -o font $(pkg-config --cflags --libs freetype2)
   font <JetBrainsMono-Medium.ttf> <menu.font>
   Limine takes 256 letters (code page 437), one bit a dot, 8 dots wide and as high as you like. These are 32 high and shown
   twice as wide (term_font_scale 2x1), so they are twice as fine from top to bottom as an ordinary 8x16 boot font. */
#include <ft2build.h>
#include FT_FREETYPE_H
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <iconv.h>
enum { W = 8, H = 32, BASE = 25 };
static const unsigned low[32] = {0x20,0x263A,0x263B,0x2665,0x2666,0x2663,0x2660,0x2022,0x25D8,0x25CB,0x25D9,0x2642,0x2640,0x266A,0x266B,0x263C,
  0x25BA,0x25C4,0x2195,0x203C,0xB6,0xA7,0x25AC,0x21A8,0x2191,0x2193,0x2192,0x2190,0x221F,0x2194,0x25B2,0x25BC};
int main(int n, char **v) {
  FT_Library lib; FT_Face f; unsigned char out[256][H]; memset(out, 0, sizeof out);
  double wide = n > 3 ? atof(v[3]) : 13.334, tall = n > 4 ? atof(v[4]) : 26.667;
  if (n < 3 || FT_Init_FreeType(&lib) || FT_New_Face(lib, v[1], 0, &f)) return 1;
  FT_Set_Char_Size(f, wide * 64, tall * 64, 72, 72);
  iconv_t c = iconv_open("UTF-32LE", "CP437");
  for (int i = 0; i < 256; i++) {
    unsigned u = 0; char in = i, *a = &in, *b = (char *)&u; size_t x = 1, y = 4;
    if (i < 32) u = low[i]; else if (i == 127) u = 0x2302; else iconv(c, &a, &x, &b, &y);
    int box = i >= 0xB0 && i <= 0xDF;                       /* lines and blocks have to touch: not moved to the grid */
    if (!FT_Get_Char_Index(f, u) || FT_Load_Char(f, u, FT_LOAD_RENDER | FT_LOAD_TARGET_MONO | (box ? FT_LOAD_NO_HINTING : FT_LOAD_FORCE_AUTOHINT))) continue;
    FT_Bitmap *m = &f->glyph->bitmap;
    for (unsigned r = 0; r < m->rows; r++) for (unsigned q = 0; q < m->width; q++) if (m->buffer[r * m->pitch + q / 8] >> (7 - q % 8) & 1) {
      int px = f->glyph->bitmap_left + (int)q, py = BASE - f->glyph->bitmap_top + (int)r;
      if (px >= 0 && px < W && py >= 0 && py < H) out[i][py] |= 0x80 >> px;
    }
  }
  FILE *o = fopen(v[2], "wb"); return !o || fwrite(out, sizeof out, 1, o) != 1 || fclose(o);
}
