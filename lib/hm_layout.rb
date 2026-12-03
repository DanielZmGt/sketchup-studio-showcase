# LayOut helpers for scripted drawing sets (SketchUp 2024+, Layout Ruby API).
# Sheet coordinates are millimetres from the sheet's top-left corner, y down.
# Model coordinates are millimetres. Load after hm.rb:
#   load "O:/sketchup-studio/lib/hm_layout.rb"; HML.doc = $lo
#
# API notes found in SketchUp 2024 (24.0):
# - Layout::Path closes with `close` (there is no `close!`).
# - A LinearDimension's own style ignores font size and stroke width; set them on the
#   sub-styles DIMENSION_TEXT, DIMENSION_LINE and the two extension lines. The end
#   marks (type and size) are also read from the DIMENSION_LINE sub-style.
# - Table cells have no padding API. Cell text gets it from RTF paragraph codes:
#   \li/\ri set the left/right inset from the cell edge (replacing LayOut's own 0.71 mm),
#   \sb the space above; \sb applies to every paragraph, so it is reset after the first.
# - Transformation2d.rotation with +90 deg turns text to read top to bottom (paper y is
#   down); -90 deg reads bottom to top.
# - Text bounds are only reliable once the text is in a document (detached text
#   measures about 20 % wide), so `measure` uses a scratch document.
module HML
  K = 25.4
  BLACK = [0, 0, 0]
  GREY = [30, 30, 30]
  WHITE = [255, 255, 255]
  FT = Layout::FormattedText
  ANCH = {
    tl: FT::ANCHOR_TYPE_TOP_LEFT, cl: FT::ANCHOR_TYPE_CENTER_LEFT, bl: FT::ANCHOR_TYPE_BOTTOM_LEFT,
    tr: FT::ANCHOR_TYPE_TOP_RIGHT, cr: FT::ANCHOR_TYPE_CENTER_RIGHT, br: FT::ANCHOR_TYPE_BOTTOM_RIGHT,
    tc: FT::ANCHOR_TYPE_TOP_CENTER, cc: FT::ANCHOR_TYPE_CENTER_CENTER, bc: FT::ANCHOR_TYPE_BOTTOM_CENTER
  }

  class << self
    attr_accessor :doc
  end

  def self.pt(x, y) Geom::Point2d.new(x / K, y / K) end
  def self.bx(x, y, w, h) Geom::Bounds2d.new(x / K, y / K, w / K, h / K) end
  def self.col(c) Sketchup::Color.new(*c) end
  def self.mm(v) v * K end

  # [x0, y0, x1, y1] in sheet mm
  def self.bmm(e)
    b = e.bounds
    [b.upper_left.x * K, b.upper_left.y * K, b.lower_right.x * K, b.lower_right.y * K]
  end

  def self.add(e, layer, page = nil)
    page ? @doc.add_entity(e, layer, page) : @doc.add_entity(e, layer)
    e
  end

  def self.text_style(s, size, bold, color)
    s.font_family = "Arial"
    s.font_size = size
    s.text_bold = bold
    s.text_color = col(color)
    s
  end

  def self.style_text(t, size, bold, color)
    t.style = text_style(t.style, size, bold, color)
    unless (t.style.font_size - size).abs < 0.01 && t.style.text_bold == bold
      t.apply_style(text_style(t.style, size, bold, color), 0, t.plain_text.length)
    end
    t
  end

  def self.default_color(size) size <= 8 ? GREY : BLACK end

  # Single-line (or explicit multi-line) anchored text.
  def self.text(str, x, y, layer, page = nil, size:, bold: false, anchor: :tl, color: nil, align: nil)
    t = FT.new(str, pt(x, y), ANCH.fetch(anchor))
    add(t, layer, page)
    style_text(t, size, bold, color || default_color(size))
    if align
      s = t.style
      s.text_alignment = { left: Layout::Style::ALIGN_LEFT, center: Layout::Style::ALIGN_CENTER,
                           right: Layout::Style::ALIGN_RIGHT }[align]
      t.style = s
    end
    t
  end

  # Bounded paragraph text. With header: the first line is set header_size bold.
  # hard_wrap: break the lines here with measured widths at 96 % of (w - 1.5); LayOut's own
  # wrap in a bounded box is not stable between builds and can run the last glyph of a
  # full line past the box edge in the PDF (E-03 notes, S6 [ST-10] rebuild).
  def self.btext(str, x, y, w, h, layer, page = nil, size: 8, bold: false, header_size: nil, color: nil, hard_wrap: true)
    head_lines = nil
    if hard_wrap
      paras = str.split("\n")
      out = paras.each_with_index.map do |para, i|
        hs = header_size && i == 0
        wl = wrap(para, (w - 1.5) * 0.96, size: hs ? header_size : size, bold: hs ? true : bold)
        head_lines = wl if hs
        wl.join("\n")
      end
      str = out.join("\n")
    end
    t = FT.new(str, bx(x, y, w, h))
    add(t, layer, page)
    t.grow_mode = FT::GROW_MODE_BOUNDED
    style_text(t, size, bold, color || default_color(size))
    if header_size
      if head_lines && head_lines.size > 1
        pl = t.plain_text
        last = head_lines.last
        n = pl.index(last) + last.length
      else
        n = str.index("\n") || str.length
      end
      t.apply_style(text_style(t.style, header_size, true, BLACK), 0, n)
    end
    t
  end

  def self.stroke(e, w:, pattern: nil, fill: nil, stroked: true, color: BLACK)
    s = e.style
    s.stroked = stroked
    s.stroke_width = w if w
    s.stroke_color = col(color)
    s.stroke_pattern = pattern if pattern
    if fill
      s.solid_filled = true
      s.fill_color = col(fill)
    else
      s.solid_filled = false
    end
    e.style = s
    e
  end

  def self.path(pts, layer, page = nil, w: 0.35, pattern: nil, closed: false, fill: nil, stroked: true, color: BLACK)
    pa = Layout::Path.new(pt(*pts[0]), pt(*pts[1]))
    pts[2..-1].each { |q| pa.append_point(pt(*q)) }
    pa.close if closed
    add(pa, layer, page)
    stroke(pa, w: w, pattern: pattern, fill: fill, stroked: stroked, color: color)
  end

  def self.line(x0, y0, x1, y1, layer, page = nil, w: 0.35, pattern: nil, color: BLACK)
    path([[x0, y0], [x1, y1]], layer, page, w: w, pattern: pattern, color: color)
  end

  def self.rect(x0, y0, x1, y1, layer, page = nil, w: 0.5, fill: nil, stroked: true)
    r = Layout::Rectangle.new(bx(x0, y0, x1 - x0, y1 - y0))
    add(r, layer, page)
    stroke(r, w: w, fill: fill, stroked: stroked)
  end

  def self.circle(cx, cy, d, layer, page = nil, w: 0.5, fill: nil, stroked: true)
    e = Layout::Ellipse.new(bx(cx - d / 2.0, cy - d / 2.0, d, d))
    add(e, layer, page)
    stroke(e, w: w, fill: fill, stroked: stroked)
  end

  # Ink box of a bold 8 pt text centred at the sheet point (cx, cy), grown by pad on every side
  # (structure-spec.md [ST-11] ink rule: 1.83 mm per character, 2.0 mm high).
  def self.ink_box(str, cx, cy, pad: 0.5)
    n = str.to_s.length
    [cx - 0.915 * n - pad, cy - 1.0 - pad, cx + 0.915 * n + pad, cy + 1.0 + pad]
  end

  # [ST-16] Hatched, opaque rectangle (compacted fill): filled box with a 0.25 pt black outline
  # and 45 degree lines every sp mm (perpendicular), clipped to the box. Sheet mm.
  # holes: boxes [x0, y0, x1, y1] the lines stop at (one per text on top). clip: a box the
  # rectangle is cut to (a viewport edge).
  def self.hatch_rect(x0, y0, x1, y1, layer, page = nil, holes: [], clip: nil, sp: 1.5, fill: [208, 208, 188],
                      color: [100, 100, 80], w: 0.18)
    x0, x1 = [x0, x1].minmax; y0, y1 = [y0, y1].minmax
    if clip
      x0 = [x0, clip[0]].max; y0 = [y0, clip[1]].max; x1 = [x1, clip[2]].min; y1 = [y1, clip[3]].min
      return nil if x1 <= x0 || y1 <= y0
    end
    rect(x0, y0, x1, y1, layer, page, w: 0.25, fill: fill)
    clipl = lambda do |a, b, box|
      t0 = 0.0; t1 = 1.0
      dx = b[0] - a[0]; dy = b[1] - a[1]
      [[-dx, a[0] - box[0]], [dx, box[2] - a[0]], [-dy, a[1] - box[1]], [dy, box[3] - a[1]]].each do |pp, qq|
        if pp.abs < 1e-9
          return nil if qq < 0
          next
        end
        t = qq / pp
        pp < 0 ? t0 = [t0, t].max : t1 = [t1, t].min
      end
      t1 > t0 ? [t0, t1] : nil
    end
    c = x0 - (y1 - y0)
    while c < x1
      a = [c, y1]; b = [c + (y1 - y0), y0]
      span = clipl.(a, b, [x0, y0, x1, y1])
      if span
        dx = b[0] - a[0]; dy = b[1] - a[1]
        pieces = [span]
        holes.each do |h|
          cut = clipl.(a, b, h)
          next unless cut
          pieces = pieces.flat_map do |s0, s1|
            out = []
            out << [s0, [s1, cut[0]].min] if cut[0] > s0
            out << [[s0, cut[1]].max, s1] if cut[1] < s1
            out.select { |q0, q1| q1 > q0 }
          end
        end
        pieces.each do |s0, s1|
          next if (s1 - s0) * Math.hypot(dx, dy) < 0.3
          line(a[0] + dx * s0, a[1] + dy * s0, a[0] + dx * s1, a[1] + dy * s1, layer, page, w: w, color: color)
        end
      end
      c += sp * Math.sqrt(2)
    end
    [x0, y0, x1, y1]
  end

  # ---- viewports -------------------------------------------------------------

  def self.viewport(skp, x, y, w, h, layer, page, scene:, n:, lw:)
    vp = Layout::SketchUpModel.new(skp, bx(x, y, w, h))
    add(vp, layer, page)
    idx = vp.scenes.index(scene)
    raise "scene not found: #{scene}" unless idx && idx > 0
    vp.current_scene = idx
    vp.render_mode = Layout::SketchUpModel::HYBRID_RENDER
    vp.scale = 1.0 / n
    vp.preserve_scale_on_resize = true
    vp.display_background = false
    vp.line_weight = lw
    vp
  end

  # model mm -> sheet mm [x, y]
  def self.m2p(vp, x, y, z = 0)
    q = vp.model_to_paper_point(Geom::Point3d.new(x.mm, y.mm, z.mm))
    [q.x * K, q.y * K]
  end

  # corners: [[model_pt, [sheet_x, sheet_y]], [model_pt, [sheet_x, sheet_y]]]
  # Returns the two error vectors (sheet mm).
  def self.registration(vp, corners)
    corners.map do |mp, sp|
      q = m2p(vp, *mp)
      [(q[0] - sp[0]).round(3), (q[1] - sp[1]).round(3)]
    end
  end

  # ---- dimensions ------------------------------------------------------------

  # text_fill: an [r, g, b] background behind the value (white keeps a value readable over
  # a dark footing or a section fill; tested in SketchUp 2024: the DIMENSION_TEXT sub-style
  # takes solid_filled / fill_color and the PDF draws the box).
  def self.dim_style(dm, n, size: 9, arrow: 2.0, text_fill: nil)
    sty = Layout::Style
    dm.auto_scale = false
    dm.scale = 1.0 / n
    s = dm.style
    s.set_dimension_units(sty::DECIMAL_MILLIMETERS, 1.0)
    s.suppress_dimension_units = true
    s.start_arrow_type = sty::ARROW_SLASH_RIGHT
    s.end_arrow_type = sty::ARROW_SLASH_RIGHT
    s.start_arrow_size = arrow
    s.end_arrow_size = arrow
    s.dimension_rotation_alignment = sty::DIMENSION_TEXT_PARALLEL
    s.dimension_vertical_alignment = sty::DIMENSION_TEXT_ABOVE
    s.stroke_width = 0.35
    ts = s.get_sub_style(sty::DIMENSION_TEXT)
    text_style(ts, size, false, BLACK)
    if text_fill
      ts.solid_filled = true
      ts.fill_color = col(text_fill)
    end
    s.set_sub_style(sty::DIMENSION_TEXT, ts)
    [sty::DIMENSION_LINE, sty::DIMENSION_START_EXTENSION_LINE, sty::DIMENSION_END_EXTENSION_LINE].each do |k|
      ls = s.get_sub_style(k)
      ls.stroke_width = 0.35
      if k == sty::DIMENSION_LINE
        # the end marks live on the dimension-line sub-style: sizes set only on the
        # main style read back (and draw) as 3.0
        ls.start_arrow_type = sty::ARROW_SLASH_RIGHT
        ls.end_arrow_type = sty::ARROW_SLASH_RIGHT
        ls.start_arrow_size = arrow
        ls.end_arrow_size = arrow
      end
      s.set_sub_style(k, ls)
    end
    dm.style = s
    dm
  end

  # a, b: model points of the stations on the anchor line; c: a model point on the
  # dimension line (the anchor point a moved to the dimension line).
  # Returns [dimension, displayed value, station error mm, line error mm].
  def self.dim(vp, a, b, c, n, layer, page, size: 9, text_fill: nil)
    dim_paper(m2p(vp, *a), m2p(vp, *b), m2p(vp, *c), n, layer, page, size: size, text_fill: text_fill)
  end

  # the same with sheet points: p0, p1 the stations, q a point on the dimension line
  def self.dim_paper(p0, p1, q, n, layer, page, size: 9, text_fill: nil)
    dx = p1[0] - p0[0]; dy = p1[1] - p0[1]; l = Math.hypot(dx, dy)
    nx = -dy / l; ny = dx / l
    h = (q[0] - p0[0]) * nx + (q[1] - p0[1]) * ny
    best = nil
    [h, -h].each do |hh|
      dm = Layout::LinearDimension.new(pt(*p0), pt(*p1), hh / K)
      add(dm, layer, page)
      dim_style(dm, n, size: size, text_fill: text_fill)
      # dimension line = the path whose start lies furthest from the anchor line
      paths = dm.entities.select { |e| e.is_a?(Layout::Path) }
      dl = paths.max_by do |pa|
        sp = pa.start_point
        ((sp.x * K - p0[0]) * nx + (sp.y * K - p0[1]) * ny).abs
      end
      sp = dl.start_point
      err = Math.hypot(sp.x * K - q[0], sp.y * K - q[1])
      ep = dl.end_point
      err = [err, Math.hypot(ep.x * K - q[0], ep.y * K - q[1])].min
      if err < 0.6
        best = dm
        break
      else
        @doc.remove_entity(dm)
      end
    end
    raise "dimension side not found" unless best
    se = [best.start_connection_point, best.end_connection_point].zip([p0, p1]).map do |cp, pp|
      Math.hypot(cp.x * K - pp[0], cp.y * K - pp[1])
    end.max rescue nil
    [best, best.text.display_text, se]
  end

  # Move a dimension's value by (dx, dy) sheet mm from where LayOut put it. LayOut then
  # draws a leader from the middle of the dimension line to the value (tested in SketchUp
  # 2024: `text.transform!` then `dm.text = text`); the leader takes the DIMENSION_LEADER_LINE
  # sub-style, set here to 0.25 with a small dot on the dimension line.
  # LayOut ends its leader on the side of the text bounds, 2.3 mm short of the glyphs when the
  # value sits beside the line rather than under it. leader: :own hides it and draws a
  # 0.25 line with a 1.0 dot from `from` (the dimension line's midpoint, sheet mm) to the
  # glyph box instead (layer: where that line goes).
  def self.dim_move(dm, dx, dy, leader: true, from: nil, layer: nil, page: nil)
    t = dm.text
    t.transform!(Geom::Transformation2d.translation(Geom::Vector2d.new(dx / K, dy / K)))
    dm.text = t
    if leader == :own
      dim_move_style(dm, false)
      g = dim_glyph_box(dm.text, 0.0)
      cx = (g[0] + g[2]) / 2.0; cy = (g[1] + g[3]) / 2.0
      a = Keys.attach(cx, cy, g[2] - g[0], g[3] - g[1], from[0], from[1])
      line(from[0], from[1], a[0], a[1], layer, page, w: 0.25)
      circle(from[0], from[1], 1.0, layer, page, w: 0.2, fill: BLACK)
      return dm
    end
    dim_move_style(dm, leader)
  end

  def self.dim_move_style(dm, leader)
    sty = Layout::Style
    s = dm.style
    ls = s.get_sub_style(sty::DIMENSION_LEADER_LINE)
    ls.stroke_width = 0.25
    ls.start_arrow_type = sty::ARROW_FILLED_CIRCLE
    ls.start_arrow_size = 1.0
    ls.end_arrow_type = sty::ARROW_NONE
    s.set_sub_style(sty::DIMENSION_LEADER_LINE, ls)
    dm.style = s
    dm.leader_line_type = leader ? Layout::LinearDimension::LEADER_LINE_TYPE_SINGLE_SEGMENT :
                                   Layout::LinearDimension::LEADER_LINE_TYPE_HIDDEN
    dm
  end

  # glyph box of a dimension value (sheet mm): LayOut's text bounds add about 2.3 mm at
  # each end of the line of text (see Keys::PAD_X), along the text's direction
  def self.dim_glyph_box(ft, pad = 0.3)
    x0, y0, x1, y1 = bmm(ft)
    if x1 - x0 >= y1 - y0
      [x0 + 2.3 - pad, y0 + 0.4 - pad, x1 - 2.3 + pad, y1 - 0.4 + pad]
    else
      [x0 + 0.4 - pad, y0 + 2.3 - pad, x1 - 0.4 + pad, y1 - 2.3 + pad]
    end
  end

  # LayOut draws each extension line about 0.1 in past the dimension line, away from the
  # anchors; the overshoot is not among the dimension's entities (measured in the PDF:
  # 2.5 mm on every sheet).
  EXT_OVERSHOOT = 2.6

  # a dimension's drawn lines and value in sheet mm:
  # { segs: [[p, q], ...] (dimension line, extension lines with their overshoot, end marks,
  #   any leader),
  #   a:, b: (ends of the dimension line), u: (unit a -> b), n: (unit, anchors -> line),
  #   mid:, len:, glyph: [x0, y0, x1, y1], box: (whole text bounds = the white box) }
  def self.dim_geom(dm)
    pp = ->(p) { [p.x * K, p.y * K] }
    a = pp.(dm.start_extent_point); b = pp.(dm.end_extent_point)
    c = pp.(dm.start_connection_point)
    len = Math.hypot(b[0] - a[0], b[1] - a[1])
    u = [(b[0] - a[0]) / len, (b[1] - a[1]) / len]
    nx = a[0] - c[0]; ny = a[1] - c[1]; nl = Math.hypot(nx, ny)
    n = nl > 1e-6 ? [nx / nl, ny / nl] : [-u[1], u[0]]
    segs = []
    dm.entities.to_a.each do |e|
      next unless e.is_a?(Layout::Path)
      pts = e.points.map { |q| pp.(q) }
      pts.each_cons(2) { |p, q| segs << [p, q] }
    end
    o = EXT_OVERSHOOT
    # each extension line's overshoot past the dimension line; where the dimension line is
    # closer to its anchor than LayOut's 3.17 offset, LayOut draws the extension line from
    # the connection point (E-03 macizos y), unlike the path it reports
    c1 = pp.(dm.end_connection_point)
    [[c, a], [c1, b]].each do |cp, ep|
      near = Math.hypot(ep[0] - cp[0], ep[1] - cp[1]) < 3.6
      segs << [near ? cp : ep, [ep[0] + n[0] * o, ep[1] + n[1] * o]]
    end
    # the slash end marks (2.0, drawn about 0.85 mm each way): an X of 0.9 mm half-size at
    # each end of the dimension line
    [a, b].each do |p|
      [[1, 1], [1, -1]].each do |su, sn|
        dx = (u[0] * su + n[0] * sn) * 0.9; dy = (u[1] * su + n[1] * sn) * 0.9
        segs << [[p[0] - dx, p[1] - dy], [p[0] + dx, p[1] + dy]]
      end
    end
    { segs: segs, a: a, b: b, u: u, n: n, mid: [(a[0] + b[0]) / 2.0, (a[1] + b[1]) / 2.0], len: len,
      glyph: dim_glyph_box(dm.text, 0.0), box: bmm(dm.text) }
  end

  # Fit dimension values (general rule): a value that does not fit between its own
  # extension lines with `clear` mm each side, that any line strikes, or (trigger) that
  # covers drawn geometry, moves to the cheapest free spot, in this order of preference:
  #   1. along its own span (stays beside the line, no leader);
  #   2. off the line, on either side (inner side only with `inner_ok`), with a 0.25 leader
  #      and a dot from the middle of the dimension line;
  #   3. last resort: just past one of its extension lines, beside the line, no leader (it
  #      would read as part of the next span).
  # Clearances: 0.5 mm plus up to one grid cell from lines, 2.0 mm from other text.
  # g: HML::Grid of every fixed obstacle (lines, text widened, drawn geometry), finished;
  # texts: boxes of fixed texts (a leader never crosses one); segs: fixed lines (a leader
  # may cross them at a cost). recs: [{ dm:, fill:, trigger: }] in placing order.
  # Returns one report per moved value.
  # keyspots: [[x, y, r, box], ...] where the sheet's keys will put their dots (box: the
  # bounds of a small keyed element, a castillo, or nil). A moved value is drawn before the
  # keys, so it keeps clear of them: its leader keeps Keys::LEAD_CLEAR from every key dot
  # and never crosses a small keyed element (it would read as pointing at that element or
  # its key, [ST-15-fix] 14), and its glyphs keep LEAD_CLEAR from every key dot.
  # solid: a Grid of the plan's solid drawn elements only (castillos, walls, beams; no
  # slab fills): a moved value's leader never crosses one (a value moved behind a wall,
  # its leader across the wall beside a castillo, reads as that castillo's).
  def self.fit_dims(recs, g, texts, segs, layer, page, clear: 0.8, inner_ok: true, zone: [22, 12, 697, 588], keyspots: [],
                    solid: nil)
    placed = [] # boxes and leaders of values moved in this pass, and of the ones that stay
    out = []
    # first the values that stay: obstacles for the moved ones
    todo = recs.select do |r|
      why = fit_why(r, segs, clear)
      r[:why] = why
      if why.empty?
        gl = dim_glyph_box(r[:dm].text, 0.0)
        placed << { box: [gl[0] - 1.5, gl[1] - 1.5, gl[2] + 1.5, gl[3] + 1.5], segs: [] }
      end
      !why.empty?
    end
    todo.each do |r|
      dm = r[:dm]
      gm = dim_geom(dm)
      u = gm[:u]; n = gm[:n]; mid = gm[:mid]; l = gm[:len]
      gl = gm[:glyph]
      horiz = u[0].abs > 0.5
      w = horiz ? gl[2] - gl[0] : gl[3] - gl[1]
      h = horiz ? gl[3] - gl[1] : gl[2] - gl[0]
      gc = [(gl[0] + gl[2]) / 2.0, (gl[1] + gl[3]) / 2.0]
      sc = (gc[0] - mid[0]) * u[0] + (gc[1] - mid[1]) * u[1]
      dc = (gc[0] - mid[0]) * n[0] + (gc[1] - mid[1]) * n[1]
      # full text bounds around the glyphs (the white box of a filled value)
      bw = horiz ? gm[:box][2] - gm[:box][0] : gm[:box][3] - gm[:box][1]
      bh = horiz ? gm[:box][3] - gm[:box][1] : gm[:box][2] - gm[:box][0]
      why = r[:why]
      boxat = lambda do |s, d, ww, hh, pad|
        cx = mid[0] + u[0] * s + n[0] * d; cy = mid[1] + u[1] * s + n[1] * d
        hx = (horiz ? ww : hh) / 2.0 + pad; hy = (horiz ? hh : ww) / 2.0 + pad
        [cx - hx, cy - hy, cx + hx, cy + hy]
      end
      cands = []
      if w + 2 * clear <= l
        s = -l / 2.0 + w / 2.0 + clear
        while s <= l / 2.0 - w / 2.0 - clear + 1e-6
          cands << [0.4 * (s - sc).abs, s, dc, false]
          s += 0.25
        end
      end
      [-1, 1].each do |sg|
        5.times { |k| cands << [40.0 + 0.4 * k * 0.25, sg * (l / 2.0 + clear + w / 2.0 + k * 0.25), dc, false] }
      end
      reach = l / 2.0 + w / 2.0 + 10.0
      # in its own row past an extension line, with a leader back to its span
      [-1, 1].each do |sg|
        s = sg * (l / 2.0 + clear + w / 2.0)
        while s.abs <= reach
          cands << [6.0 + 0.3 * (s - sc).abs, s, dc, true]
          s += sg * 0.5
        end
      end
      [1, -1].each do |side|
        next if side < 0 && !(r.key?(:inner_ok) ? r[:inner_ok] : inner_ok)
        d0 = h / 2.0 + 1.1 # 0.6 clear of the line after the 0.5 pad (more than one 0.3 cell)
        24.times do |j|
          d = side * (d0 + 0.5 * j)
          next if (d - dc).abs < 0.3
          s = -reach
          while s <= reach
            # the inner side (between the line and the anchors) costs more: a value there sits
            # among the elements it measures
            cands << [1.5 + 0.5 * (d - dc).abs + 0.3 * (s - sc).abs + (side < 0 ? 2.5 : 0.0), s, d, true]
            s += 0.5
          end
        end
      end
      cands.sort_by! { |c| c[0] }
      best = nil
      rej = Hash.new(0)
      cands.each do |cost, s, d, lead|
        break if best && cost >= best[0]
        gb = boxat.(s, d, w, h, 0.0)
        tb = r[:fill] ? boxat.(s, d, bw, bh, 0.2) : boxat.(s, d, w, h, 0.5)
        next if tb[0] < zone[0] || tb[1] < zone[1] || tb[2] > zone[2] || tb[3] > zone[3]
        (rej[:grid] += 1; next) unless g.count(*tb) == 0
        rej[:placed] += 1 if placed.any? { |p| Keys.overlap?(tb, p[:box]) || p[:segs].any? { |a, b| Keys.seg_rect?(a, b, tb) } }
        next if placed.any? { |p| Keys.overlap?(tb, p[:box]) || p[:segs].any? { |a, b| Keys.seg_rect?(a, b, tb) } }
        next if r[:trigger] && r[:trigger].call(boxat.(s, d, bw, bh, 0.0))
        if keyspots.any? { |kx, ky, kr, _| Math.hypot([gb[0] - kx, 0, kx - gb[2]].max, [gb[1] - ky, 0, ky - gb[3]].max) < kr + Keys::LEAD_CLEAR }
          rej[:keys] += 1; next
        end
        total = cost
        lseg = nil
        if lead
          cx = (gb[0] + gb[2]) / 2.0; cy = (gb[1] + gb[3]) / 2.0
          at = Keys.attach(cx, cy, gb[2] - gb[0], gb[3] - gb[1], mid[0], mid[1])
          lseg = [mid, at]
          (rej[:leader] += 1; next) if (texts + placed.map { |p| p[:box] }).any? { |t| Keys.seg_rect?(mid, at, t) }
          if keyspots.any? { |kx, ky, kr, kb| Keys.pt_seg_dist(kx, ky, mid, at) < kr + Keys::LEAD_CLEAR + Keys::LEAD_HW || (kb && Keys.seg_rect?(mid, at, kb)) }
            rej[:keys] += 1; next
          end
          (rej[:solid] += 1; next) if solid && Keys.geo_len(solid, mid, at, nil) > 0
          total += 3.0 * segs.count { |p, q| Keys.seg_seg?(mid, at, p, q) }
          # and a leader over drawn elements or text reads badly: cost per mm of it
          total += 0.8 * Keys.geo_len(g, mid, at, nil)
        end
        best = [total, s, d, lead, gb, lseg] if best.nil? || total < best[0]
      end
      unless best
        out << { val: dm.text.plain_text, why: why, failed: true, at: gl.map { |v| v.round(1) } }
        next
      end
      _, s, d, lead, gb, lseg = best
      dx = (gb[0] + gb[2]) / 2.0 - gc[0]; dy = (gb[1] + gb[3]) / 2.0 - gc[1]
      dim_move(dm, dx, dy, leader: lead ? :own : false, from: mid, layer: layer, page: page)
      ng = dim_glyph_box(dm.text, 0.0)
      placed << { box: [ng[0] - 1.5, ng[1] - 1.5, ng[2] + 1.5, ng[3] + 1.5], segs: lseg ? [lseg] : [] }
      out << { rej: rej, val: dm.text.plain_text, why: why, lead: lead, to: ng.map { |v| v.round(1) },
               shift: [s - sc, d - dc].map { |v| v.round(2) } }
    end
    out
  end

  # why a value must move: [:span] (does not fit between its extension lines with clear),
  # [:struck] (a line crosses its glyphs), [:geometry] (its box covers a trigger element)
  def self.fit_why(r, segs, clear)
    gm = dim_geom(r[:dm])
    u = gm[:u]; mid = gm[:mid]; l = gm[:len]; gl = gm[:glyph]
    horiz = u[0].abs > 0.5
    w = horiz ? gl[2] - gl[0] : gl[3] - gl[1]
    sc = ((gl[0] + gl[2]) / 2.0 - mid[0]) * u[0] + ((gl[1] + gl[3]) / 2.0 - mid[1]) * u[1]
    why = []
    why << :span if sc - w / 2.0 < -l / 2.0 + clear || sc + w / 2.0 > l / 2.0 - clear
    gp = [gl[0] - 0.1, gl[1] - 0.1, gl[2] + 0.1, gl[3] + 0.1]
    why << :struck if segs.any? { |p, q| Keys.seg_rect?(p, q, gp) }
    why << :geometry if r[:trigger] && r[:trigger].call(gm[:box])
    why
  end

  # ---- text measurement and tables -------------------------------------------

  def self.meas_doc
    @meas ||= Layout::Document.new
  end

  def self.measure(str, size: 8, bold: false)
    @mcache ||= {}
    key = [str, size, bold]
    return @mcache[key] if @mcache[key]
    d = meas_doc
    t = FT.new(str, Geom::Point2d.new(1, 1), FT::ANCHOR_TYPE_TOP_LEFT)
    d.add_entity(t, d.layers.first, d.pages.first)
    style_text(t, size, bold, BLACK)
    b = t.bounds
    r = [b.width * K, b.height * K]
    d.remove_entity(t)
    @mcache[key] = r
  end

  # Greedy word wrap with measured widths; returns the lines.
  def self.wrap(str, width, size: 8, bold: false)
    out = []
    str.split("\n").each do |para|
      words = para.split(" ")
      cur = ""
      words.each do |w|
        cand = cur.empty? ? w : "#{cur} #{w}"
        if cur.empty? || measure(cand, size: size, bold: bold)[0] <= width
          cur = cand
        else
          out << cur
          cur = w
        end
      end
      out << cur
    end
    out
  end

  # Inner padding of a table cell's text, in sheet mm: side = left and right inset of the
  # text from the cell edge; top = extra space above the first line (LayOut puts the cap
  # top of 8 pt text about 0.5 mm under the cell edge, so 0.5 brings it to 1.0).
  def self.cell_padding(ft, side, top)
    tw = ->(mm) { (mm / 25.4 * 1440).round }
    bs = "\\"
    par = bs + "par\r\n"
    r = ft.rtf.sub(bs + "pard" + bs + "ltrpar",
                   bs + "pard" + bs + "ltrpar" + bs + "li#{tw.(side)}" + bs + "ri#{tw.(side)}" + bs + "sb#{tw.(top)}")
    r = r.sub(par, par + bs + "sb0 ") if r.scan(par).size > 1
    ft.rtf = r
    ft
  end

  # Rotate an entity about a sheet point (mm) by deg degrees.
  def self.rotate(e, cx, cy, deg)
    e.transform!(Geom::Transformation2d.rotation(pt(cx, cy), deg.degrees))
    e
  end

  # rows: array of string arrays; row 0 is the header (bold).
  # Row height 2.5 + 3.5 n, n = lines of its longest cell, wrapped at (col width - pad).
  # Returns [table, rows_lines, height].
  def self.table(x, y, widths, rows, layer, page, pad: 2.0, edge: 0.5, top_pad: 0.5)
    # n = wrapped lines; a cell whose glyphs fall back to a taller font (RichEdit sets
    # "≥" in Cambria Math) counts as many 3.5 mm lines as its measured height needs.
    # LayOut's own wrap overfills the PDF by about 1-2 %, which clips the last glyph of a
    # full line, so cells are hard-wrapped here at 97 % of (width - pad).
    wrapped = rows.each_with_index.map do |row, i|
      row.each_with_index.map { |c, j| wrap(c, (widths[j] - pad) * 0.97, bold: i == 0) }
    end
    lines = wrapped.each_with_index.map do |row, i|
      row.map do |wl|
        h = measure(wl.join("
"), bold: i == 0)[1]
        [wl.size, ((h - 0.3) / 3.5).ceil].max
      end.max
    end
    heights = lines.map { |n| 2.5 + 3.5 * n }
    total = heights.sum
    tb = Layout::Table.new(bx(x, y, widths.sum, total), rows.size, widths.size)
    add(tb, layer, page)
    widths.each_with_index { |w, j| tb.get_column(j).width = w / K }
    heights.each_with_index { |h, i| tb.get_row(i).height = h / K }
    rows.each_with_index do |row, i|
      row.each_with_index do |c, j|
        ft = FT.new(wrapped[i][j].join("
"), Geom::Bounds2d.new(0, 0, 1, 1))
        style_text(ft, 8, i == 0, GREY)
        cell_padding(ft, pad / 2.0, top_pad) if pad > 0
        tb[i, j].data = ft
      end
    end
    rows.size.times do |i|
      r = tb.get_row(i)
      [:top_edge_style, :bottom_edge_style].each do |m|
        s = r.send(m); s.stroke_width = edge; s.stroke_color = col(BLACK); r.send("#{m}=", s)
      end
    end
    widths.size.times do |j|
      c = tb.get_column(j)
      [:left_edge_style, :right_edge_style].each do |m|
        s = c.send(m); s.stroke_width = edge; s.stroke_color = col(BLACK); c.send("#{m}=", s)
      end
    end
    [tb, lines, total]
  end
end

# ---- element keys with leaders (plan sheets) ----------------------------------
# Places text keys clear of drawn geometry, other text and other leaders, each with a
# straight leader and a dot on its element. All coordinates are sheet mm (y down).
#
#   g = HML::Grid.new(x0, y0, x1, y1)          occupancy of the area keys may use
#   g.fill_rect(...) / g.fill_poly(loops, clip) obstacles (drawn geometry, page items)
#   g.block_outside(rects)                     cells outside every allowed rect
#   g.finish                                   builds the summed-area table
#   HML::Keys.place(items, g, layer, page, st) -> report
#
# item: { text:, size:, anchors: [[x, y], ...], own: [x0, y0, x1, y1] (the leader may
#         cross it freely), area: [x0, y0, x1, y1] (optional: placed inside it, no
#         leader, nearest to pref: [x, y]) }
# st:   state shared by every call on one sheet: { boxes: [], segs: [], dimsegs: [], dimtexts: [] }
#       (dimsegs: dimension and extension lines; dimtexts: glyph boxes of dimension values)
module HML
  class Grid
    attr_reader :x0, :y0, :x1, :y1, :res

    def initialize(x0, y0, x1, y1, res = 0.4)
      @x0 = x0; @y0 = y0; @x1 = x1; @y1 = y1; @res = res
      @nx = ((x1 - x0) / res).ceil
      @ny = ((y1 - y0) / res).ceil
      @g = Array.new(@nx * @ny, 0)
    end

    def ci(x) ((x - @x0) / @res).floor end
    def cj(y) ((y - @y0) / @res).floor end

    def fill_rect(a, b, c, d)
      i0 = [ci(a), 0].max; i1 = [ci(c), @nx - 1].min
      j0 = [cj(b), 0].max; j1 = [cj(d), @ny - 1].min
      return if i1 < i0 || j1 < j0
      (j0..j1).each { |j| r = j * @nx; (i0..i1).each { |i| @g[r + i] = 1 } }
    end

    # loops: [[ [x, y], ... ], ...] filled even-odd (outer loop plus holes); clip: rect
    def fill_poly(loops, clip = nil)
      ys = loops.flatten(1).map { |p| p[1] }
      ya = ys.min; yb = ys.max
      ya = [ya, clip[1]].max if clip
      yb = [yb, clip[3]].min if clip
      return if yb <= ya
      ([cj(ya), 0].max..[cj(yb), @ny - 1].min).each do |j|
        yc = @y0 + (j + 0.5) * @res
        xs = []
        loops.each do |l|
          l.each_with_index do |p, k|
            q = l[(k + 1) % l.size]
            next if (p[1] <= yc) == (q[1] <= yc)
            xs << p[0] + (yc - p[1]) * (q[0] - p[0]) / (q[1] - p[1])
          end
        end
        xs.sort!
        xs.each_slice(2) do |xa, xb|
          next unless xb
          xa = [xa, clip[0]].max if clip
          xb = [xb, clip[2]].min if clip
          next if xb <= xa
          i0 = [((xa - @x0) / @res - 0.5).ceil, 0].max
          i1 = [((xb - @x0) / @res - 0.5).floor, @nx - 1].min
          r = j * @nx
          (i0..i1).each { |i| @g[r + i] = 1 } if i1 >= i0
        end
      end
    end

    # block every cell whose centre lies in none of the rects
    def block_outside(rects)
      @ny.times do |j|
        yc = @y0 + (j + 0.5) * @res
        r = j * @nx
        @nx.times do |i|
          xc = @x0 + (i + 0.5) * @res
          @g[r + i] = 1 unless rects.any? { |a, b, c, d| xc >= a && xc <= c && yc >= b && yc <= d }
        end
      end
    end

    def finish
      w = @nx + 1
      @s = Array.new(w * (@ny + 1), 0)
      @ny.times do |j|
        run = 0
        r = j * @nx
        b0 = j * w; b1 = (j + 1) * w
        @nx.times do |i|
          run += @g[r + i]
          @s[b1 + i + 1] = @s[b0 + i + 1] + run
        end
      end
      self
    end

    # occupied cells overlapping the rect (anything outside the grid counts as occupied)
    def count(a, b, c, d)
      return 1 if a < @x0 || b < @y0 || c > @x1 || d > @y1
      i0 = [ci(a), 0].max; i1 = [ci(c), @nx - 1].min
      j0 = [cj(b), 0].max; j1 = [cj(d), @ny - 1].min
      w = @nx + 1
      @s[(j1 + 1) * w + i1 + 1] - @s[j0 * w + i1 + 1] - @s[(j1 + 1) * w + i0] + @s[j0 * w + i0]
    end

    # a thin line (outline of a soft fill, a leader): cells along the segment
    def fill_seg(p, q, clip = nil)
      l = Math.hypot(q[0] - p[0], q[1] - p[1])
      n = [(l / (@res / 2.0)).ceil, 1].max
      (0..n).each do |k|
        x = p[0] + (q[0] - p[0]) * k / n.to_f; y = p[1] + (q[1] - p[1]) * k / n.to_f
        next if clip && (x < clip[0] || x > clip[2] || y < clip[1] || y > clip[3])
        i = ci(x); j = cj(y)
        @g[j * @nx + i] = 1 if i >= 0 && j >= 0 && i < @nx && j < @ny
      end
    end

    def occ?(x, y)
      i = ci(x); j = cj(y)
      return true if i < 0 || j < 0 || i >= @nx || j >= @ny
      @g[j * @nx + i] == 1
    end
  end

  module Keys
    MARGIN = 0.8     # clear space around a key's glyph box
    # LayOut text bounds add about 2.3 mm left and right of the glyphs (measured: "K22"
    # 9.72, "K22K22" 14.85 at 8 pt) and about 0.4 mm above and below caps-only keys
    PAD_X = 4.59
    PAD_Y = 0.8
    LEAD_W = 0.25
    DOT = 0.9

    def self.overlap?(a, b) a[0] < b[2] && b[0] < a[2] && a[1] < b[3] && b[1] < a[3] end

    # segment p-q meets rect r (Liang-Barsky)
    def self.seg_rect?(p, q, r)
      x0, y0 = p; dx = q[0] - x0; dy = q[1] - y0
      t0 = 0.0; t1 = 1.0
      [[-dx, x0 - r[0]], [dx, r[2] - x0], [-dy, y0 - r[1]], [dy, r[3] - y0]].each do |pp, qq|
        if pp.abs < 1e-12
          return false if qq < 0
        else
          t = qq / pp
          if pp < 0 then t0 = [t0, t].max else t1 = [t1, t].min end
          return false if t0 > t1
        end
      end
      true
    end

    def self.seg_seg?(a, b, c, d)
      o = ->(p, q, r) { (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0]) }
      d1 = o.(a, b, c); d2 = o.(a, b, d); d3 = o.(c, d, a); d4 = o.(c, d, b)
      ((d1 > 0) != (d2 > 0)) && ((d3 > 0) != (d4 > 0))
    end

    def self.pt_seg_dist(x, y, p, q)
      dx = q[0] - p[0]; dy = q[1] - p[1]; l2 = dx * dx + dy * dy
      t = l2 < 1e-12 ? 0.0 : [[((x - p[0]) * dx + (y - p[1]) * dy) / l2, 0.0].max, 1.0].min
      Math.hypot(x - p[0] - t * dx, y - p[1] - t * dy)
    end

    # distance between segments a-b and c-d (0 when they cross)
    def self.seg_seg_dist(a, b, c, d)
      return 0.0 if seg_seg?(a, b, c, d)
      [pt_seg_dist(a[0], a[1], c, d), pt_seg_dist(b[0], b[1], c, d),
       pt_seg_dist(c[0], c[1], a, b), pt_seg_dist(d[0], d[1], a, b)].min
    end

    # distance from segment a-b to rect r (0 when it touches or enters it)
    def self.seg_rect_dist(a, b, r)
      return 0.0 if seg_rect?(a, b, r)
      cs = [[r[0], r[1]], [r[2], r[1]], [r[2], r[3]], [r[0], r[3]]]
      (0..3).map { |j| seg_seg_dist(a, b, cs[j], cs[(j + 1) % 4]) }.min
    end

    # Leader rule of the set ([ST-15-fix] 10(g)): a leader keeps LEAD_CLEAR from other
    # leaders (and never crosses one), from dots it does not target and from texts. The
    # clearance of a key leader a-b (b on its element) against what is already on the sheet:
    # st[:segs] (key leaders placed), st[:leads] (leaders of moved dimension values),
    # st[:dots] ([x, y, r]: their dots and the key dots placed), st[:dimglyphs] (glyph boxes
    # of dimension values, unpadded), st[:boxes] (key boxes, MARGIN around the glyphs) and
    # st[:ptexts] (glyph boxes of the other page texts). Measured from the line's edge
    # (0.25 pt lines, half width LEAD_HW).
    LEAD_CLEAR = 1.0
    LEAD_HW = 0.045
    def self.lead_clear(a, b, st)
      m = 9e9
      ((st[:segs] || []) + (st[:leads] || [])).each { |p, q| m = [m, seg_seg_dist(a, b, p, q) - 2 * LEAD_HW].min }
      (st[:dots] || []).each do |x, y, r|
        next if Math.hypot(x - b[0], y - b[1]) < 0.3 + r # the dot of its own target
        m = [m, pt_seg_dist(x, y, a, b) - r - LEAD_HW].min
      end
      ((st[:dimglyphs] || []) + (st[:ptexts] || [])).each { |r| m = [m, seg_rect_dist(a, b, r) - LEAD_HW].min }
      (st[:boxes] || []).each do |r|
        g = [r[0] + MARGIN, r[1] + MARGIN, r[2] - MARGIN, r[3] - MARGIN]
        m = [m, seg_rect_dist(a, b, g) - LEAD_HW].min
      end
      m
    end

    # a leader a-b that runs along the line p-q (within tol for more than len mm) reads as
    # part of that line (E-04: a key leader lying on a dimension line)
    def self.along?(a, b, p, q, tol = 0.35, len = 1.2)
      return false if [a[0], b[0]].max < [p[0], q[0]].min - tol || [a[0], b[0]].min > [p[0], q[0]].max + tol
      return false if [a[1], b[1]].max < [p[1], q[1]].min - tol || [a[1], b[1]].min > [p[1], q[1]].max + tol
      ux = b[0] - a[0]; uy = b[1] - a[1]; vx = q[0] - p[0]; vy = q[1] - p[1]
      lu = Math.hypot(ux, uy); lv = Math.hypot(vx, vy)
      return false if lu < 1e-6 || lv < 1e-6
      return false if (ux * vy - uy * vx).abs / (lu * lv) > 0.26 # more than 15 degrees apart
      n = (lu / 0.2).ceil
      hit = (0..n).count { |k| pt_seg_dist(a[0] + ux * k / n.to_f, a[1] + uy * k / n.to_f, p, q) < tol }
      hit * lu / (n + 1) > len
    end

    # where the leader leaves the text box (box widened 0.4)
    def self.attach(cx, cy, w, h, ax, ay)
      dx = ax - cx; dy = ay - cy
      tx = dx.abs < 1e-9 ? 1e9 : (w / 2.0 + 0.4) / dx.abs
      ty = dy.abs < 1e-9 ? 1e9 : (h / 2.0 + 0.4) / dy.abs
      t = [tx, ty, 1.0].min
      [cx + t * dx, cy + t * dy]
    end

    # length (mm) of a leader that runs over occupied cells, outside its own element
    def self.geo_len(g, p, q, own)
      l = Math.hypot(q[0] - p[0], q[1] - p[1])
      n = [(l / 0.4).ceil, 1].max
      c = 0
      (0..n).each do |k|
        x = p[0] + (q[0] - p[0]) * k / n.to_f; y = p[1] + (q[1] - p[1]) * k / n.to_f
        next if own && x >= own[0] && x <= own[2] && y >= own[1] && y <= own[3]
        c += 1 if g.occ?(x, y)
      end
      c * l / (n + 1)
    end

    def self.box_at(cx, cy, w, h, m = MARGIN)
      [cx - w / 2.0 - m, cy - h / 2.0 - m, cx + w / 2.0 + m, cy + h / 2.0 + m]
    end

    # a key centre: [score, leaders, box] or nil
    def self.try(it, cx, cy, w, h, g, st, d, strict)
      bx = box_at(cx, cy, w, h)
      return nil unless g.count(*bx) == 0
      return nil if st[:boxes].any? { |b| overlap?(bx, b) }
      return nil if st[:segs].any? { |p, q| seg_rect?(p, q, bx) }
      leaders = []
      pen = 0.0
      it[:anchors].each do |ax, ay|
        a = attach(cx, cy, w, h, ax, ay)
        return nil if st[:boxes].any? { |b| seg_rect?(a, [ax, ay], [b[0] + 0.2, b[1] + 0.2, b[2] - 0.2, b[3] - 0.2]) }
        crossings = st[:segs].count { |p, q| seg_seg?(a, [ax, ay], p, q) }
        return nil if strict && crossings > 0
        pen += 25.0 * crossings
        # dimension and extension lines (st[:dimsegs]): crossing one is allowed but costly;
        # running along one is not
        if st[:dimsegs]
          pen += 12.0 * st[:dimsegs].count { |p, q| seg_seg?(a, [ax, ay], p, q) }
          along = st[:dimsegs].count { |p, q| along?(a, [ax, ay], p, q) }
          return nil if strict && along > 0
          pen += 30.0 * along
        end
        # dimension values (st[:dimtexts], glyph boxes): a leader never strikes through one
        if st[:dimtexts]
          hit = st[:dimtexts].count { |r| seg_rect?(a, [ax, ay], r) }
          return nil if strict && hit > 0
          pen += 40.0 * hit
        end
        # the leader rule (lead_clear): applied where the sheet lists the leaders of its
        # moved dimension values (st[:leads])
        if st[:leads]
          ok = lead_clear(a, [ax, ay], st) >= LEAD_CLEAR
          return nil if strict && !ok
          pen += 25.0 unless ok
        end
        pen += 1.5 * geo_len(g, a, [ax, ay], it[:own])
        leaders << [a, [ax, ay]]
      end
      [d + pen, leaders, bx]
    end

    def self.centre(it)
      [it[:anchors].sum { |a| a[0] } / it[:anchors].size.to_f, it[:anchors].sum { |a| a[1] } / it[:anchors].size.to_f]
    end

    # dirs: directions sampled at each distance; fine: steps of 0.5 mm at every distance
    # (the default steps 1.5 mm past 6 mm)
    def self.search(it, g, st, maxd, strict, dirs: 32, fine: false)
      w, h = it[:wh]
      cx0, cy0 = centre(it)
      multi = it[:anchors].size > 1
      best = nil
      d = multi ? 0.0 : 2.0
      while d <= maxd
        break if best && d > best[0]
        dirs.times do |k|
          an = 2 * Math::PI * k / dirs.to_f
          ux = Math.cos(an); uy = Math.sin(an)
          t = multi ? d : d + ux.abs * w / 2.0 + uy.abs * h / 2.0
          cx = cx0 + ux * t; cy = cy0 + uy * t
          r = try(it, cx, cy, w, h, g, st, d, strict)
          next unless r
          sc = r[0] + 0.15 * uy.abs # slight preference for keys beside their element
          best = [sc, r[1], r[2], [cx, cy]] if best.nil? || sc < best[0]
        end
        d += fine ? 0.5 : (d < 6 ? 0.75 : 1.5)
      end
      best
    end

    def self.area_spot(it, g, st)
      w, h = it[:wh]
      a = it[:area]
      px, py = it[:pref]
      cands = []
      x = a[0] + w / 2.0 + 0.6
      while x <= a[2] - w / 2.0 - 0.6
        y = a[1] + h / 2.0 + 0.6
        while y <= a[3] - h / 2.0 - 0.6
          cands << [Math.hypot(x - px, y - py), x, y]
          y += 0.5
        end
        x += 0.5
      end
      cands.sort_by! { |c| c[0] }
      cands.each do |_, cx, cy|
        bx = box_at(cx, cy, w, h)
        next unless g.count(*bx) == 0
        next if st[:boxes].any? { |b| overlap?(bx, b) }
        next if st[:segs].any? { |p, q| seg_rect?(p, q, bx) }
        return [cx, cy, bx]
      end
      nil
    end

    # free positions near the element on the bare grid (fewest first = placed first)
    def self.freedom(it, g)
      w, h = it[:wh]
      cx0, cy0 = centre(it)
      n = 0
      [1.5, 3.0, 4.5, 6.0, 8.0].each do |d|
        16.times do |k|
          an = 2 * Math::PI * k / 16.0
          ux = Math.cos(an); uy = Math.sin(an)
          t = d + ux.abs * w / 2.0 + uy.abs * h / 2.0
          n += 1 if g.count(*box_at(cx0 + ux * t, cy0 + uy * t, w, h)) == 0
        end
      end
      n
    end

    def self.draw(it, cx, cy, leaders, layer, page)
      t = HML.text(it[:text], cx, cy, layer, page, size: it[:size], bold: true, anchor: :cc,
                   color: it[:color] || GREY, align: it[:text].include?("\n") ? :center : nil)
      leaders.each do |a, b|
        HML.line(a[0], a[1], b[0], b[1], layer, page, w: LEAD_W)
        dot = HML.circle(b[0], b[1], DOT, layer, page, w: 0.2, fill: BLACK)
        HML.stroke(dot, w: 0.2, fill: BLACK, color: WHITE)
      end
      t
    end

    def self.place(items, g, layer, page, st, maxd: 30.0)
      items.each do |it|
        w, h = HML.measure(it[:text], size: it[:size], bold: true)
        it[:wh] = [w - PAD_X, h - PAD_Y]
      end
      report = []
      areas = items.select { |it| it[:area] }
      points = items.reject { |it| it[:area] }
      areas.each do |it|
        r = area_spot(it, g, st)
        if r
          cx, cy, bx = r
          draw(it, cx, cy, [], layer, page)
          st[:boxes] << bx
          report << { text: it[:text], at: [cx.round(1), cy.round(1)], area: true }
        else
          points << it.merge(area: nil, anchors: [it[:pref]])
        end
      end
      points.each { |it| it[:free] = freedom(it, g) }
      points.sort_by! { |it| [it[:free], -it[:wh][0]] }
      points.each do |it|
        best = search(it, g, st, maxd, true)
        relaxed = false
        # far from its element the 32 directions leave gaps of several mm: a strict spot
        # is looked for again on a fine pattern before the rules are relaxed
        best ||= search(it, g, st, maxd, true, dirs: 128, fine: true)
        unless best
          best = search(it, g, st, maxd * 2, false)
          relaxed = true
        end
        unless best
          report << { text: it[:text], failed: true }
          next
        end
        _, leaders, bx, (cx, cy) = best
        draw(it, cx, cy, leaders, layer, page)
        st[:boxes] << bx
        leaders.each { |s| st[:segs] << s }
        leaders.each { |_, b| st[:dots] << [b[0], b[1], DOT / 2.0] } if st[:dots]
        report << { text: it[:text], at: [cx.round(1), cy.round(1)],
                    lead: leaders.map { |a, b| Math.hypot(b[0] - a[0], b[1] - a[1]).round(1) }, relaxed: relaxed }
      end
      report
    end
  end

  # Split an axis-aligned sheet segment a-b around every rect it passes through (rects
  # already widened by the caller); returns the pieces at least min_len long.
  def self.split_segment(a, b, rects, min_len: 1.5)
    horiz = (a[1] - b[1]).abs < 1e-6
    k = horiz ? 0 : 1
    lo, hi = [a[k], b[k]].minmax
    cut = rects.select { |r| Keys.seg_rect?(a, b, r) }.map { |r| horiz ? [r[0], r[2]] : [r[1], r[3]] }.sort
    pieces = []
    cur = lo
    cut.each do |c0, c1|
      pieces << [cur, c0] if c0 > cur
      cur = [cur, c1].max
    end
    pieces << [cur, hi] if hi > cur
    pieces.select { |p0, p1| p1 - p0 >= min_len }.map do |p0, p1|
      horiz ? [[p0, a[1]], [p1, a[1]]] : [[a[0], p0], [a[0], p1]]
    end
  end
end

# ---- axes (ejes) ----------------------------------------------------------------
# Axis lines are dash-dot 0.25 pt grey lines between sheet points, broken around the
# texts, dimension values and lines and circles already on the page; bubbles are ø 8
# circles (0.35 pt, white fill) with the axis name in 10 pt bold.
module HML
  AXIS_GREY = [120, 120, 120]
  AXIS_BUBBLE = 8.0

  def self.axis_bubble(cx, cy, name, layer, page, d: AXIS_BUBBLE)
    c = circle(cx, cy, d, layer, page, w: 0.35, fill: WHITE)
    t = text(name, cx, cy, layer, page, size: 10, bold: true, anchor: :cc, color: BLACK)
    [c, t]
  end

  # an axis-aligned line item for break_items: its bounds widened by m, with its direction
  def self.seg_item(p, q, m)
    dir = (p[1] - q[1]).abs < 1e-6 ? :h : ((p[0] - q[0]).abs < 1e-6 ? :v : nil)
    { r: [[p[0], q[0]].min - m, [p[1], q[1]].min - m, [p[0], q[0]].max + m, [p[1], q[1]].max + m], dir: dir }
  end

  # what a line drawn now must break around: every text and dimension value (bounds +
  # tm), every dimension line and extension line (+ lm) and every circle (+ cm).
  # [{ r: [x0, y0, x1, y1], dir: :h / :v / nil }]: a line item (dir) only breaks a line
  # that crosses it, never one parallel to it. skip: dimensions whose lines are ignored
  # (the entre-ejes chain, whose extension lines lie on the axes).
  def self.break_items(page, skip: [], tm: 1.0, lm: 0.8, cm: 1.0)
    out = []
    page.nonshared_entities.to_a.each do |e|
      case e
      when Layout::LinearDimension
        e.entities.to_a.each do |s|
          if s.is_a?(Layout::FormattedText)
            x0, y0, x1, y1 = bmm(s)
            out << { r: [x0 - tm, y0 - tm, x1 + tm, y1 + tm] }
          elsif s.is_a?(Layout::Path) && !skip.include?(e)
            pts = s.points.map { |q| [q.x * K, q.y * K] }
            pts.each_cons(2) { |p, q| out << seg_item(p, q, lm) }
          end
        end
      when Layout::FormattedText
        x0, y0, x1, y1 = bmm(e)
        out << { r: [x0 - tm, y0 - tm, x1 + tm, y1 + tm] }
      when Layout::Ellipse
        x0, y0, x1, y1 = bmm(e)
        out << { r: [x0 - cm, y0 - cm, x1 + cm, y1 + cm] }
      end
    end
    out
  end

  # callouts in one row: texts in equal columns from x0 to x1, tops at sheet y, ordered by
  # their targets' x so the leaders do not cross; each leader leaves its text's top edge
  # (bottom edge when the target is below) as nearly vertical as the text allows, with a
  # dot at the target. items: [[str, [tx, ty] or nil], ...] (targets in sheet mm).
  # clear: the leader starts at least this far above the cap tops (0.3 under the box top)
  # or below the descenders (at the box bottom), as Detail#callout's clear
  def self.callout_row(items, x0, x1, y, layer, page, gap: 4.0, size: 8, clear: nil)
    n = items.size
    w = (x1 - x0 - gap * (n - 1)) / n.to_f
    items.sort_by { |_, t| t ? t[0] : 1e9 }.each_with_index.map do |(str, tgt), i|
      tx = x0 + i * (w + gap)
      t = text(wrap(str, w - 0.5, size: size).join("\n"), tx, y, layer, page, size: size)
      next t unless tgt
      bx0, by0, bx1, by1 = bmm(t)
      gx0 = bx0 + 2.3; gx1 = bx1 - 2.3
      sx = [[tgt[0], gx0 + 0.5].max, gx1 - 0.5].min
      sy = if clear
             tgt[1] < by0 ? by0 + 0.3 - clear : by1 + clear
           else
             tgt[1] < by0 ? by0 - 0.2 : by1 + 0.2
           end
      line(sx, sy, tgt[0], tgt[1], layer, page, w: 0.25)
      circle(tgt[0], tgt[1], 0.8, layer, page, w: 0.1, fill: BLACK)
      t
    end
  end

  # dash-dot axis line a-b (axis-aligned, sheet mm) broken around items; returns the pieces
  def self.axis_line(a, b, items, layer, page, w: 0.25, color: AXIS_GREY, min_len: 1.5)
    dir = (a[1] - b[1]).abs < 1e-6 ? :h : :v
    rects = items.reject { |it| it[:dir] && it[:dir] == dir }.map { |it| it[:r] }
    split_segment(a, b, rects, min_len: min_len).each do |p, q|
      line(p[0], p[1], q[0], q[1], layer, page, w: w, pattern: Layout::Style::STROKE_PATTERN_DASH_DOT, color: color)
    end
  end
end

# ---- 2D details drawn in LayOut (no model viewport) ----------------------------
# A Detail maps local millimetres (x right, y up, real size) to the sheet at 1:n, from
# the sheet point (ox, oy) of the local origin. Everything it draws goes on one layer
# and page; dimensions are LayOut linear dimensions at the detail's scale, read back
# and checked against the local distance (recorded in #dims).
module HML
  class Detail
    attr_reader :n, :dims, :layer, :page

    # dim_layer: where the dimensions go (default: layer)
    def initialize(ox, oy, n, layer, page, dim_layer: nil)
      @ox = ox; @oy = oy; @n = n.to_f; @layer = layer; @page = page; @dims = []; @dim_layer = dim_layer || layer
    end

    def p(x, y) [@ox + x / @n, @oy - y / @n] end

    def rect(x0, y0, x1, y1, fill: nil, w: 0.35, stroked: true)
      a = p(x0, y0); b = p(x1, y1)
      HML.rect([a[0], b[0]].min, [a[1], b[1]].min, [a[0], b[0]].max, [a[1], b[1]].max, @layer, @page,
               w: w, fill: fill, stroked: stroked)
    end

    def poly(pts, fill: nil, w: 0.35, closed: true, pattern: nil, color: HML::BLACK)
      HML.path(pts.map { |x, y| p(x, y) }, @layer, @page, w: w, pattern: pattern, closed: closed, fill: fill, color: color)
    end

    def line(x0, y0, x1, y1, w: 0.35, pattern: nil, color: HML::BLACK)
      a = p(x0, y0); b = p(x1, y1)
      HML.line(a[0], a[1], b[0], b[1], @layer, @page, w: w, pattern: pattern, color: color)
    end

    # a filled rectangle whose listed edges are break lines (:l, :r, :b, :t = x0, x1, y0,
    # y1); the other edges are drawn as lines of weight w
    def cut_rect(x0, y0, x1, y1, fill:, breaks: [], w: 0.35)
      rect(x0, y0, x1, y1, fill: fill, stroked: false)
      { l: [x0, y0, x0, y1], r: [x1, y0, x1, y1], b: [x0, y0, x1, y0], t: [x0, y1, x1, y1] }.each do |k, (a, b, c, e)|
        breaks.include?(k) ? brk(a, b, c, e) : line(a, b, c, e, w: w)
      end
    end

    # [ST-16] compacted-fill hatch over a local rectangle (see HML.hatch_rect); break edges as cut_rect
    # (breaks: :l, :r, :b, :t). holes: sheet-mm boxes the hatch lines stop at.
    def hatch_rect(x0, y0, x1, y1, holes: [], breaks: [], w: 0.35)
      a = p(x0, y0); b = p(x1, y1)
      HML.hatch_rect(a[0], a[1], b[0], b[1], @layer, @page, holes: holes)
      { l: [x0, y0, x0, y1], r: [x1, y0, x1, y1], b: [x0, y0, x1, y0], t: [x0, y1, x1, y1] }.each do |k, (qa, qb, qc, qd)|
        breaks.include?(k) ? brk(qa, qb, qc, qd) : line(qa, qb, qc, qd, w: w)
      end
    end

    # a bar in section: a black dot at true size, with a minimum graded by bar size so the
    # sizes still read apart at 1:20 (structure-spec.md [ST-15-fix] item 6): #5 (ø15.9 and
    # up) 0.80 mm, #4 (ø12 to 15) 0.65 mm, #3 and smaller 0.50 mm
    def self.bar_floor(dia)
      dia >= 15.0 ? 0.8 : (dia >= 12.0 ? 0.65 : 0.5)
    end

    def bar(x, y, dia)
      c = p(x, y)
      HML.circle(c[0], c[1], [dia / @n, Detail.bar_floor(dia)].max, @layer, @page, w: 0.1, fill: HML::BLACK)
    end

    # a bar or stirrup in elevation or plan (polyline)
    def rebar(pts, w: 0.5, closed: false)
      HML.path(pts.map { |x, y| p(x, y) }, @layer, @page, w: w, closed: closed)
    end

    # break line from (x0, y0) to (x1, y1), with a zigzag in the middle
    def brk(x0, y0, x1, y1)
      a = p(x0, y0); b = p(x1, y1)
      dx = b[0] - a[0]; dy = b[1] - a[1]; l = Math.hypot(dx, dy)
      ux = dx / l; uy = dy / l; nx = -uy; ny = ux
      m = [(a[0] + b[0]) / 2.0, (a[1] + b[1]) / 2.0]
      z = 1.0
      pts = [a, [m[0] - ux * z, m[1] - uy * z], [m[0] - ux * z * 0.4 + nx * z * 1.4, m[1] - uy * z * 0.4 + ny * z * 1.4],
             [m[0] + ux * z * 0.4 - nx * z * 1.4, m[1] + uy * z * 0.4 - ny * z * 1.4], [m[0] + ux * z, m[1] + uy * z], b]
      HML.path(pts, @layer, @page, w: 0.25)
    end

    # linear dimension between local points a and b; off: local vector from a to the
    # dimension line. The value is read back and recorded against the local distance.
    def dim(a, b, off, size: 8)
      dm, val, = HML.dim_paper(p(*a), p(*b), p(a[0] + off[0], a[1] + off[1]), @n, @dim_layer, @page, size: size)
      exp = Math.hypot(b[0] - a[0], b[1] - a[1])
      @dims << { val: val, exp: exp.round(1), ok: (val.to_f - exp).abs <= 1 }
      dm
    end

    # text at a local point
    def text(str, x, y, anchor: :cl, size: 8, bold: false, color: nil)
      c = p(x, y)
      HML.text(str, c[0], c[1], @layer, @page, size: size, bold: bold, anchor: anchor, color: color)
    end

    # a callout: str hard-wrapped to width (sheet mm), anchored at the sheet point (tx, ty),
    # with a 0.25 leader from the text to the local point `at` and a dot there.
    # clear: the leader starts at least this far from the glyphs. LayOut's box of an 8 pt
    # text sits about 0.7 mm left of the ink, 3.7 mm right of the widest line, 0.3 mm above
    # the accents and at the descenders (measured in the PDF, E-11, [ST-15]); the default
    # estimate (2.3 / 0.4 inset) starts a left-going leader on the first letters of a line
    # lead: where the leader leaves the text. nil: on the line from the text's centre to the
    # target; :vertical: straight up or down from the top or bottom edge, at the target's x
    # (clamped to the text); :first: from the left end of the first line, so a target level
    # with the middle of the text is reached at an angle, not along a line drawn there.
    def callout(str, tx, ty, at, width: 60, anchor: :tl, size: 8, clear: nil, lead: nil)
      lines = HML.wrap(str, width, size: size)
      t = HML.text(lines.join("\n"), tx, ty, @layer, @page, size: size, anchor: anchor)
      return t unless at
      x0, y0, x1, y1 = HML.bmm(t)
      if clear
        m = clear - 0.4 # Keys.attach adds 0.4
        gx0 = x0 + 0.7 - m; gx1 = x1 - 3.7 + m; gy0 = y0 + 0.3 - m; gy1 = y1 + m
      else
        gx0 = x0 + 2.3; gx1 = x1 - 2.3; gy0 = y0 + 0.4; gy1 = y1 - 0.4
      end
      a = p(*at)
      s = case lead
          when :vertical
            sx = [[a[0], gx0 + 0.5].max, gx1 - 0.5].min
            [sx, a[1] < gy0 ? gy0 - 0.4 : gy1 + 0.4]
          when :first
            [gx0 - 0.4, y0 + 0.3 + HML.measure(lines[0], size: size)[1] / 2.0 - 0.4]
          else
            Keys.attach((gx0 + gx1) / 2.0, (gy0 + gy1) / 2.0, gx1 - gx0, gy1 - gy0, a[0], a[1])
          end
      raise "callout target inside its text: #{str[0, 30]}" if Math.hypot(a[0] - s[0], a[1] - s[1]) < 0.3
      HML.line(s[0], s[1], a[0], a[1], @layer, @page, w: 0.25)
      HML.circle(a[0], a[1], 0.8, @layer, @page, w: 0.1, fill: HML::BLACK)
      t
    end

    # a callout whose leader runs around the texts beside it: from the left edge of its
    # first line out to the sheet x `rail`, along it to the target's height, then to the
    # target (callouts stacked in a column, all pointing at a drawing above them).
    # knee: a sheet y for the run from the rail toward the target, when the target's own
    # height would cut something (a break-line zigzag); the run stops short and meets the
    # target at 45 degrees
    def callout_elbow(str, tx, ty, at, rail:, width: 60, size: 8, knee: nil)
      lines = HML.wrap(str, width, size: size)
      t = HML.text(lines.join("\n"), tx, ty, @layer, @page, size: size, anchor: :tl)
      x0, y0, = HML.bmm(t)
      ly = y0 + 0.4 + HML.measure(lines[0], size: size)[1] / 2.0 - 0.4
      a = p(*at)
      pts = if knee
              dx = (a[1] - knee).abs * (a[0] > rail ? 1 : -1)
              [[tx - 0.6, ly], [rail, ly], [rail, knee], [a[0] - dx, knee], a]
            else
              [[tx - 0.6, ly], [rail, ly], [rail, a[1]], a]
            end
      HML.path(pts, @layer, @page, w: 0.25)
      HML.circle(a[0], a[1], 0.8, @layer, @page, w: 0.1, fill: HML::BLACK)
      t
    end

    # a level mark: an open triangle with its tip on the level line at local (x, z), text beside
    def level(x, z, str, side: :right)
      c = p(x, z)
      HML.path([[c[0], c[1]], [c[0] - 1.2, c[1] - 1.6], [c[0] + 1.2, c[1] - 1.6]], @layer, @page, w: 0.25, closed: true)
      if side == :right
        HML.text(str, c[0] + 1.8, c[1] - 1.0, @layer, @page, size: 8, anchor: :cl)
      else
        HML.text(str, c[0] - 1.8, c[1] - 1.0, @layer, @page, size: 8, anchor: :cr)
      end
    end
  end
end
