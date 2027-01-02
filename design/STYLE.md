# Style

Apple native and minimal. If tvOS has a standard way to do it, use that.

- **Top bar:** `TabView` with Home, Films, Series, Search, Settings.
- **Posters:** 280 x 420 points, 48 apart, corners 12. Large images (780 x 1170), so they stay sharp in 4K.
- **Focus:** the system highlight on the poster. The name shows only under the focused poster, and its space is always reserved, so nothing jumps.
- **Continue Watching:** the first row on Home, only if there is something in it. The same posters with a thin progress bar. Hold to remove.
- **Title page:** the background fills the screen, dark at the bottom where the text is. Name, one line of facts, three lines of story, then Play, or the season and its episodes. Episodes are 400 x 225 with their number and name.
- **Streams:** a standard list per add-on, in the add-on's own order and words.
- **Player:** Apple's player screen. A small label with the sound format, such as Dolby 5.1, for five seconds.
- **Loading:** grey shapes with the final size. A row that fails disappears. Only if everything fails there is a message with Try Again.
- **Text:** system font and text styles. Row titles use `headline`, names use `caption`.
- **Color:** none of our own. Posters bring the color.
- **Icon:** a tilted DVD in warm champagne silver, on dark grey that gets almost black at the bottom. The Top Shelf banner has the same disc with the name Bijou in Inter Display Bold. The source layers and banners are in `design/icon`, and `scripts/make-icon.py` makes the sizes from them. Do not redraw or change them.
