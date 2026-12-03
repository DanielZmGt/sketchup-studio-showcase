# HM — house-modelling helpers for SketchUp 2024 Pro, driven through the sketchup MCP.
#
#   load "O:/sketchup-studio/lib/hm.rb"; HM.setup
#
# Conventions (docs/conventions.md): millimetres, +X east, +Y north, finished floor z = 0.
# Geometry lives in named top-level containers; the container carries the tag.
module HM
  STUDIO = "O:/sketchup-studio"

  def self.model; Sketchup.active_model; end
  def self.pt(x, y, z); Geom::Point3d.new(x.mm, y.mm, z.mm); end
  def self.m; @m or raise "HM.setup has not run in this SketchUp session"; end

  # ---- setup -------------------------------------------------------------
  def self.setup
    uo = model.options["UnitsOptions"]
    uo["LengthFormat"] = 0; uo["LengthUnit"] = 2; uo["LengthPrecision"] = 0
    model.options["PageOptions"]["ShowTransition"] = false
    @m = {
      wall: mat("Aplanado blanco", [242,240,235]), wood: mat("Cedro", [158,108,68]),
      roof: mat("Impermeabilizante", [96,98,102]), alu: mat("Aluminio negro", [35,36,38]),
      glass: mat("Vidrio", [165,200,220], 0.3), floor: mat("Concreto pulido", [200,196,188]),
      conc: mat("Concreto aparente", [150,148,142]), deck: mat("Ipe", [120,80,52]),
      grass: mat("Pasto", [112,150,78]), water: mat("Agua de alberca", [70,160,205], 0.75),
      tile: mat("Azulejo", [225,228,230]), fab: mat("Tela de sofa", [128,132,138]),
      bed: mat("Lino", [236,234,228]), oak: mat("Encino", [196,160,112]),
      white: mat("Laca blanca", [248,248,246]), door: mat("Nogal", [95,62,40]),
      rug: mat("Tapete de lana", [205,198,186]), tint: mat("Vidrio tintado", [40,50,60], 0.7),
      label: mat("Texto 3D", [30,30,30]), dark: mat("Gris carbon", [58,60,63]),
      # Materiales de un proyecto posterior (spec D2, "Materiales"). mat_keep: si el modelo ya trae el
      # material (p. ej. un "Espejo" propio), se queda como está y no se recolorea.
      trav: mat_keep("Travertino", [222,210,188]), basalt: mat_keep("Basalto", [62,62,64]),
      porc: mat_keep("Porcelanato piedra", [214,205,190]), quartz: mat_keep("Cuarzo", [236,234,230]),
      eva: mat_keep("EVA azul", [32,72,140]), steel: mat_keep("Acero negro", [30,30,32]),
      lglass: mat_keep("Vidrio laminado", [165,200,220], 0.3), mirror: mat_keep("Espejo", [200,205,210]),
      inox: mat_keep("Acero inoxidable", [176,178,180]),  # spec D2 R1a: herraje del costal, gárgolas
      rconc: mat_keep("Concreto reforzado", [168,164,156]), # spec R2a: piezas de concreto reforzado
      gravel: mat_keep("Grava", [190,188,182]),           # spec R3: azotea de la suite
      leaf: mat_keep("Follaje", [86,120,64]),             # spec R3b: copas de los árboles
      soil: mat_keep("Sustrato", [96,74,56]),             # spec R3e: sustrato de la jardinera
      lbox: mat_keep("Fondo rótulo", [255,255,255])       # spec R3f-e: fondo de rótulos
    }
    true
  end

  # Like mat, but an existing material of that name is returned untouched (its colour, alpha and
  # texture stay). For materials added to setup later, so older models that already own one keep it.
  def self.mat_keep(name, rgb, alpha = 1.0)
    model.materials[name] || mat(name, rgb, alpha)
  end

  def self.mat(name, rgb, alpha = 1.0)
    mt = model.materials[name] || model.materials.add(name)
    mt.color = Sketchup::Color.new(*rgb)
    mt.alpha = alpha
    mt
  end

  def self.tag(name)
    model.layers[name] || model.layers.add(name)
  end

  # Top-level group named +name+, tagged +tagname+; returns its entities.
  def self.container(name, tagname = name)
    g = model.entities.grep(Sketchup::Group).find { |e| e.name == name }
    unless g
      g = model.entities.add_group
      g.name = name
      g.layer = tag(tagname)
    end
    g.entities
  end

  # ---- primitives --------------------------------------------------------
  # Axis-aligned box as its own group. Corners in any order; skips slivers < 1 mm.
  def self.box(ents, x0, y0, z0, x1, y1, z1, mt = nil, name = nil)
    x0, x1 = [x0, x1].minmax; y0, y1 = [y0, y1].minmax; z0, z1 = [z0, z1].minmax
    return nil if x1 - x0 < 1 || y1 - y0 < 1 || z1 - z0 < 1
    g = ents.add_group
    f = g.entities.add_face(pt(x0,y0,z0), pt(x1,y0,z0), pt(x1,y1,z0), pt(x0,y1,z0))
    f.reverse! if f.normal.z < 0
    f.pushpull((z1 - z0).mm)
    g.material = mt if mt
    g.name = name if name
    g.set_attribute("hm", "box", true)   # lets clean_seams recognise it after buried faces are removed
    g
  end

  # Rebuild an existing group as a new one in the same parent: the block receives the parent's
  # entities and returns the new group (HM.box, HM.extrude, ...). Name, material and tag of the old
  # group are carried over, plus every attribute key (hm/id included) the new group does not already
  # set: the new group's own values (hm/box, hm/slab rects) always win. Then the old group is erased.
  # For spec reworks that resize or reshape a named element in place. Returns the new group.
  def self.replace_group(g)
    ents = g.parent.entities
    ng = yield(ents)
    raise "replace_group: block made no group" unless ng.is_a?(Sketchup::Group)
    ng.name = g.name
    ng.material = g.material
    ng.layer = g.layer
    (g.attribute_dictionaries || []).each do |d|
      nd = ng.attribute_dictionary(d.name)
      d.each_pair { |k, v| ng.set_attribute(d.name, k, v) unless nd && nd.keys.include?(k) }
    end
    g.erase!
    ng
  end

  # Resize an HM.box group to new corners (mm), keeping name, material, tag and attributes.
  def self.replace_box(g, x0, y0, z0, x1, y1, z1)
    replace_group(g) { |ents| box(ents, x0, y0, z0, x1, y1, z1) }
  end

  # Mueve los vértices de un grupo sin reconstruirlo: nombre, persistent_id, material y atributos se quedan.
  # El bloque recibe x, y, z del vértice en mm (ejes del grupo) y devuelve su nueva posición. Para ajustar una
  # pieza (un arranque de poste, un perno) cuando su forma no cambia. Devuelve cuántos vértices se movieron.
  def self.remap(g)
    vs = g.entities.grep(Sketchup::Edge).flat_map(&:vertices).uniq
    moves = vs.map do |v|
      q = v.position
      nx, ny, nz = yield(q.x.to_mm, q.y.to_mm, q.z.to_mm)
      [v, pt(nx, ny, nz) - q]
    end.reject { |_, d| d.length.to_mm < 0.0005 }
    g.entities.transform_by_vectors(moves.map(&:first), moves.map(&:last)) unless moves.empty?
    moves.size
  end

  # Give one side of an HM.box group its own material (a deck with a white underside, a wall with
  # a different inside finish). side: :bottom :top :west :east :south :north (the group's own axes).
  # The finish is stored on the group, so it survives HM.rebox and repeated HM.clean_seams passes.
  # Returns the number of faces painted (0 when that side is wholly buried; it is still recorded).
  SIDES = { west: [0, -1], east: [0, 1], south: [1, -1], north: [1, 1], bottom: [2, -1], top: [2, 1] }.freeze
  def self.paint_face(g, side, mt)
    ax, sg = SIDES.fetch(side)
    lb = g.local_bounds
    c = (sg > 0 ? lb.max : lb.min).to_a[ax].to_f
    n = 0
    g.entities.grep(Sketchup::Face).each do |f|
      next unless f.normal.to_a[ax] * sg > 0.9999 && (f.vertices[0].position.to_a[ax].to_f - c).abs < 0.1.mm.to_f
      next if f.material && f.material.name == BURIED      # a buried part stays transparent
      f.material = mt
      n += 1
    end
    key = "#{ax}|#{(c * 254).round}|"
    paint = (g.get_attribute("hm", "paint") || []).to_a.reject { |s| s.start_with?(key) } + [key + mt.name]
    g.set_attribute("hm", "paint", paint)
    n
  end

  # Paint only a rectangle of one plane of a group, without adding thickness: the face is split by the
  # rectangle's outline and the part inside gets +mt+ (a stair riser that is the edge of a slab).
  #   ax 0 / 1 / 2 = plane x / y / z = c; u0..u1 and v0..v1 = the rectangle along the other two axes
  #   in order (ax 0: y, z; ax 1: x, z; ax 2: x, y). mm, in the group's own axes.
  # The rectangle is stored on the group (hm/patch) and put back after every pass that rebuilds the
  # skin (clean_seams, clean_plates, reslab); its faces are flagged so those passes do not take the
  # colour as the paint of the whole plane. Returns the number of faces painted.
  def self.paint_patch(g, ax, c, u0, u1, v0, v1, mt)
    key = [ax, c, u0, u1, v0, v1].map(&:to_s)
    list = (g.get_attribute("hm", "patch") || []).to_a.reject { |s| s.split("|")[0, 6] == key }
    g.set_attribute("hm", "patch", list + [(key + [mt.name]).join("|")])
    apply_patch(g, ax, c, u0, u1, v0, v1, mt)
  end

  def self.apply_patch(g, ax, c, u0, u1, v0, v1, mt)
    u, v = [0, 1, 2] - [ax]
    corner = lambda { |pu, pv| w = [0, 0, 0]; w[ax] = c; w[u] = pu; w[v] = pv; pt(*w) }
    ps = [corner.(u0, v0), corner.(u1, v0), corner.(u1, v1), corner.(u0, v1)]
    ge = g.entities
    4.times { |i| ge.add_line(ps[i], ps[(i + 1) % 4]) }
    tol = 0.5
    n = 0
    ge.grep(Sketchup::Face).each do |f|
      next unless f.normal.to_a[ax].abs > 0.9999 && (f.vertices[0].position.to_a[ax].to_mm - c).abs < tol
      b = f.bounds; lo = b.min.to_a.map(&:to_mm); hi = b.max.to_a.map(&:to_mm)
      next unless lo[u] > u0 - tol && hi[u] < u1 + tol && lo[v] > v0 - tol && hi[v] < v1 + tol
      f.material = mt
      f.set_attribute("hm", "patch", true)
      n += 1
    end
    n
  end

  def self.reapply_patches(g)
    (g.get_attribute("hm", "patch") || []).to_a.sum do |s|
      a, c, u0, u1, v0, v1, name = s.split("|", 7)
      mt = model.materials[name]
      mt ? apply_patch(g, a.to_i, c.to_f, u0.to_f, u1.to_f, v0.to_f, v1.to_f, mt) : 0
    end
  end

  # Straight wall with openings.
  #   axis :x -> runs along X (a = x range, b = y range);  :y -> runs along Y (a = y, b = x)
  #   ops: [[start, end, sill_z, head_z, kind, swing_dir], ...]
  #     kind :win / :slide -> glass pane + black frame, mullions every <= 1600 mm
  #          :pane         -> glass pane + black perimeter frame, never a mullion (picture window)
  #          :door         -> 40 mm leaf drawn open 90 deg + floor swing arc at sill_z + 5 (so upper-floor
  #                           doors get their arc on their own floor); swing_dir +1/-1 = side of b range
  #          :open         -> plain opening (header above head_z, upstand below sill_z)
  #     optional 7th element, doors only (hinge): omitted / :start -> one leaf hinged at the start jamb
  #       (leaf start -> start + 40); :end -> one leaf hinged at the end jamb (leaf end - 40 -> end, arc
  #       centred on the end jamb); :both -> a pair of leaves of w / 2 hinged at both jambs
  #       (start -> start + 40 and end - 40 -> end), each with its own arc of radius w / 2.
  #     :win / :slide extras (a Hash as the 7th element): leaves: n -> n panes with n - 1 mullions,
  #       instead of one mullion every <= 1600 (a 1600 sliding door of 2 leaves: {leaves: 2})
  #     optional 8th element, doors only: a Hash of extras (ops without it behave as before; a Hash
  #       given as the 7th element is read as the extras with the default hinge)
  #       lite: [u0, u1, h0, h1] -> each leaf gets a glass lite (HM.door_leaf): u across the leaf
  #             from its hinge edge, h above the door sill
  #       transom: z -> the leaf stops at head; above it a steel rail (m[:alu]) the full wall
  #             thickness from head to head + 40, then a 12 mm fixed pane of "Vidrio esmerilado" on the
  #             wall centre line from head + 40 to z (in Vidrios); the wall goes on from z to z1
  #   b0_mt / b1_mt: material for the wall faces lying in plane b = b0 / b = b1 only (a cladding wall
  #     with a different inside finish); reveals, ends and the other face keep +mt+.
  #   into: name of the container the wall pieces, frames and door leaves go in (default
  #     "Estructura"; a garden boundary wall goes in "Terreno"). Glass always goes in "Vidrios".
  #   swings: nil -> door arcs go straight into the "Abatimientos" container; a name -> into that
  #     subgroup of "Abatimientos" (HM.subgroup, e.g. "Abatimientos - Planta alta" in a per-storey model).
  # The wall is a set of boxes (one per stretch between, under and over openings), each with the
  # bounds of its stretch. clean_seams then makes them and their flush neighbours read as one
  # surface (buried faces removed, shared outlines hidden).
  # Returns the last wall piece (the whole wall when there are no ops).
  def self.wall(axis, a0, a1, b0, b1, z0, z1, ops = [], mt = nil, b0_mt: nil, b1_mt: nil, into: "Estructura", swings: nil)
    s  = container(into)
    gl = container("Vidrios")
    mt ||= m[:wall]
    made = []; body = []
    mk = lambda do |ents, a, b, c, d, za, zb, mm|
      g = axis == :x ? box(ents, a, c, za, b, d, zb, mm) : box(ents, c, a, za, d, b, zb, mm)
      made << g if g && ents == s
      g
    end
    wl = lambda { |*args| g = mk.(s, *args, mt); body << g if g; g }
    cur = a0
    mid = (b0 + b1) / 2.0
    ops.sort_by { |o| o[0] }.each do |os, oe, sill, head, kind, dir, hinge_at, extra|
      extra, hinge_at = hinge_at, nil if hinge_at.is_a?(Hash)
      extra ||= {}
      top = kind == :door && extra[:transom] ? extra[:transom] : head
      wl.(cur, os, b0, b1, z0, z1)
      wl.(os, oe, b0, b1, z0, sill)
      wl.(os, oe, b0, b1, top, z1)
      case kind
      when :win, :slide, :pane
        mk.(gl, os, oe, mid - 6, mid + 6, sill, head, m[:glass])
        mk.(s, os, os + 50, mid - 30, mid + 30, sill, head, m[:alu])
        mk.(s, oe - 50, oe, mid - 30, mid + 30, sill, head, m[:alu])
        mk.(s, os, oe, mid - 30, mid + 30, sill, sill + 50, m[:alu])
        mk.(s, os, oe, mid - 30, mid + 30, head - 50, head, m[:alu])
        n = kind == :pane ? 1 : (extra[:leaves] || ((oe - os) / 1600.0).ceil)
        (1...n).each { |i| xm = os + (oe - os) * i / n.to_f; mk.(s, xm - 25, xm + 25, mid - 30, mid + 30, sill, head, m[:alu]) }
      when :door
        w = oe - os; dir ||= 1
        edge = dir > 0 ? b1 : b0
        # [hinge coordinate along the wall, +1 when the closed leaf runs toward +a from it, leaf width]
        leaves = case hinge_at
                 when nil, :start then [[os, 1, w]]
                 when :end        then [[oe, -1, w]]
                 when :both       then [[os, 1, w / 2.0], [oe, -1, w / 2.0]]
                 else raise "HM.wall: unknown door hinge #{hinge_at.inspect} (use :start, :end or :both)"
                 end
        if extra[:transom]
          mk.(s, os, oe, b0, b1, head, head + 40, m[:alu])
          mk.(gl, os, oe, mid - 6, mid + 6, head + 40, extra[:transom], satin_glass)
        end
        sw = swings ? subgroup("Abatimientos", swings) : container("Abatimientos")
        to_local = swings ? world_tr(sw.parent.instances[0]).inverse : IDENTITY   # subgroups may be offset
        leaves.each do |ha, sg, lw|
          made.concat(door_leaf(s, axis, ha, sg, edge, dir, lw, sill, head, lite: extra[:lite]))
          hinge  = axis == :x ? pt(ha, edge, sill + 5) : pt(edge, ha, sill + 5)
          along  = axis == :x ? Geom::Vector3d.new(sg,0,0) : Geom::Vector3d.new(0,sg,0)
          across = axis == :x ? Geom::Vector3d.new(0,dir,0) : Geom::Vector3d.new(dir,0,0)
          hinge  = hinge.transform(to_local)
          if along.cross(across).z > 0
            sw.add_arc(hinge, along, Z_AXIS, lw.mm, 0, Math::PI / 2)
          else
            sw.add_arc(hinge, along, Z_AXIS, lw.mm, -Math::PI / 2, 0)
          end
        end
      end
      cur = oe
    end
    wl.(cur, a1, b0, b1, z0, z1)
    bi = axis == :x ? 1 : 0
    [[b0, b0_mt], [b1, b1_mt]].each do |bv, fm|
      next unless fm
      body.each do |g|
        g.entities.grep(Sketchup::Face).each do |f|
          next unless f.normal.to_a[bi].abs > 0.999
          f.material = fm if (f.vertices[0].position.to_a[bi].to_f - bv.mm.to_f).abs < 0.1.mm.to_f
        end
      end
    end
    clean_seams(s, made)
    body.last
  end

  # The frosted door / bathroom glass ("Vidrio esmerilado", as V-01), created if the model lacks it.
  def self.satin_glass
    model.materials["Vidrio esmerilado"] || mat("Vidrio esmerilado", [232, 234, 235], 0.85)
  end

  # One 40 mm door leaf drawn open 90 deg, as HM.wall draws it, added to +ents+ (walnut, m[:door]).
  #   axis :x / :y   axis of the wall; ha = hinge coordinate along it; sg +1 when the closed leaf
  #                  runs toward +a from the hinge (the leaf's 40 then lies in ha -> ha + 40), -1 otherwise
  #   edge, dir      wall face the leaf is hinged on and the side it opens to (+1 / -1 along b)
  #   lw             leaf width (it reaches edge + dir * lw); sill, head = bottom and top of the leaf
  #   lite: [u0, u1, h0, h1] -> a glass lite: u across the leaf from its hinge edge, h above +sill+.
  #         The leaf is then four walnut pieces around the lite and a 12 mm "Vidrio esmerilado" pane on the
  #         leaf's centre plane, in Vidrios.
  # Returns the walnut groups (one, or four with a lite).
  def self.door_leaf(ents, axis, ha, sg, edge, dir, lw, sill, head, lite: nil)
    la, lb = sg > 0 ? [ha, ha + 40] : [ha - 40, ha]
    bx = lambda do |e, a0, a1, u0, u1, za, zb, mt|
      c, d = edge + dir * u0, edge + dir * u1
      axis == :x ? box(e, a0, c, za, a1, d, zb, mt) : box(e, c, a0, za, d, a1, zb, mt)
    end
    return [bx.(ents, la, lb, 0, lw, sill, head, m[:door])].compact unless lite
    u0, u1, h0, h1 = lite
    raise "HM.door_leaf: lite #{lite.inspect} does not fit a #{lw} x #{head - sill} leaf" unless
      0 < u0 && u0 < u1 && u1 < lw && 0 < h0 && h0 < h1 && h1 < head - sill
    parts = [bx.(ents, la, lb, 0, u0, sill, head, m[:door]),
             bx.(ents, la, lb, u1, lw, sill, head, m[:door]),
             bx.(ents, la, lb, u0, u1, sill, sill + h0, m[:door]),
             bx.(ents, la, lb, u0, u1, sill + h1, head, m[:door])].compact
    am = (la + lb) / 2.0
    bx.(container("Vidrios"), am - 6, am + 6, u0, u1, sill + h0, sill + h1, satin_glass)
    parts
  end

  # World transformation of a group nested in single-instance groups (a container's subgroup).
  def self.world_tr(g)
    t = g.transformation
    p = g.parent
    while p.is_a?(Sketchup::ComponentDefinition) && (inst = p.instances[0])
      t = inst.transformation * t
      p = inst.parent
    end
    t
  end

  # True for a group that is one axis-aligned box (what HM.box makes). HM.box tags its groups,
  # because clean_seams removes buried faces and a box then no longer has six of them.
  def self.box_group?(g)
    tag = g.get_attribute("hm", "box")
    return tag unless tag.nil?            # HM.box says true; HM.slab and HM.tube say false
    fs = g.entities.grep(Sketchup::Face)
    fs.size == 6 && g.entities.grep(Sketchup::Group).empty? && g.entities.grep(Sketchup::ComponentInstance).empty? &&
      fs.all? { |f| f.normal.to_a.any? { |c| c.abs > 0.9999 } }
  end

  # Record on the group which of its sides carry their own material (HM.paint_face, HM.wall's
  # b0_mt / b1_mt), read from the faces still present plus what was recorded before. Returns the list.
  def self.capture_paint(g)
    paint = (g.get_attribute("hm", "paint") || []).to_a
    g.entities.grep(Sketchup::Face).each do |f|
      next unless f.material && f.material.name != BURIED
      next if f.get_attribute("hm", "patch")   # HM.paint_patch keeps its own record
      n = f.normal.to_a
      ax = (0..2).find { |i| n[i].abs > 0.9999 } or next
      key = "#{ax}|#{(f.vertices[0].position.to_a[ax].to_f * 254).round}|"
      paint = paint.reject { |s| s.start_with?(key) } + [key + f.material.name]
    end
    g.set_attribute("hm", "paint", paint)
    paint
  end

  # Put a box group back to its plain state: six whole faces, twelve visible edges, face paint
  # (materials set on single faces, as HM.wall's b0_mt / b1_mt do) kept. Bounds do not change.
  def self.rebox(g)
    ents = g.entities
    fs = ents.grep(Sketchup::Face)
    paint = capture_paint(g)
    g.set_attribute("hm", "box", true)
    if fs.size == 6 && ents.grep(Sketchup::Edge).size == 12
      ents.grep(Sketchup::Edge).each { |e| e.hidden = false if e.hidden? }
      return g
    end
    lb = g.local_bounds
    a = lb.min.to_a.map(&:to_f); b = lb.max.to_a.map(&:to_f)
    ents.erase_entities(ents.to_a)
    f = ents.add_face([a[0], a[1], a[2]], [b[0], a[1], a[2]], [b[0], b[1], a[2]], [a[0], b[1], a[2]])
    f.reverse! if f.normal.z < 0
    f.pushpull(b[2] - a[2])
    paint.each do |s|
      ax, c, name = s.split("|", 3)
      mt = model.materials[name] or next
      ents.grep(Sketchup::Face).each do |q|
        q.material = mt if q.normal.to_a[ax.to_i].abs > 0.9999 && ((q.vertices[0].position.to_a[ax.to_i].to_f * 254).round - c.to_i).abs <= 1
      end
    end
    g
  end

  # Containers whose boxes are treated together by clean_seams: a roof deck (Azotea) and the edge
  # piece beside it (Estructura) can meet flush just like two wall pieces do, and so can a garden
  # boundary wall (Terreno) and the house wall it runs into.
  SEAM_CONTAINERS = %w[Estructura Azotea Terreno].freeze

  # Material the seam passes give to faces that lie against a neighbouring solid: fully transparent,
  # so nothing of them is drawn. It is not a finish: never assign it by hand and do not purge it.
  BURIED = "Cara oculta".freeze

  # Make flush box groups read as one surface (wall pieces, slab edges, parapets, roof decks), without
  # merging them: every piece stays its own group with its own bounds, name, container and materials.
  #   1. Faces, or parts of faces, that lie against another box get the fully transparent BURIED
  #      material. Left in the box's own material they sit edge-on behind every joint and show
  #      through it as a light hairline once the outline is gone; erased or hidden, they leave the
  #      box open to SketchUp's section fill, and a cut then looks down into the box instead of
  #      showing it solid. Transparent, they do neither: every box stays a closed solid.
  #      Between boxes of different containers this is done only for a pair that shares a hidden
  #      flush joint, so hiding a tag opens as little as possible.
  #   2. An edge stretch is hidden when the surface runs flat across it (exactly two neighbouring
  #      quadrants around it are solid) and both sides carry the same material, or when it is buried
  #      (all four quadrants solid). Corners, reveals, overhangs and material changes keep their line.
  # Pieces are rebuilt from their bounds first, so the pass is repeatable and follows changes.
  #   ents: nil, or the entities of one of SEAM_CONTAINERS -> the boxes of all those containers
  #         together; any other entities collection -> only the boxes in it.
  #   only: groups just made -> redo those and the boxes touching them (HM.wall does this);
  #         nil -> redo every box. Run HM.clean_seams after adding boxes with HM.box next to walls
  #         and after deleting or moving any box, otherwise a neighbour keeps a missing face.
  # Only HM.box groups that are direct children of the container take part: plates (HM.slab), tubes
  # and anything nested in a named group are left alone. For floor finishes see clean_plates.
  # Plates (HM.slab) in the containers, directly or inside a plain wrapper group with no hm/box
  # attribute (a floor finish split over two levels, as clean_plates walks them) count
  # as cover for hiding edges only: a box edge lying under a 3 mm floor plate (a sill's top edge, the
  # slab joint under a threshold, a door leaf's foot) is hidden, because SketchUp draws edges with a
  # depth bias and such an edge shows through the plate as a line across the floor. Plates are not
  # rebuilt here, no face is buried against them, and they never pair across containers.
  # Hidden edges show again with View > Hidden Geometry. Returns the number of hidden edge stretches.
  def self.clean_seams(ents = nil, only = nil)
    eps = 1.mm.to_f
    seam_defs = model.entities.grep(Sketchup::Group).select { |g| SEAM_CONTAINERS.include?(g.name) }.map(&:definition)
    colls = ents.nil? || seam_defs.include?(ents.parent) ? seam_defs.map(&:entities) : [ents]
    boxes = colls.flat_map { |c| c.grep(Sketchup::Group).select { |g| box_group?(g) } }
    bnd = boxes.map { |g| b = g.bounds; [g, [[b.min.to_a.map(&:to_f), b.max.to_a.map(&:to_f)]]] }
    todo = bnd
    if only
      near = only.compact.map { |g| b = g.bounds; [b.min.to_a.map(&:to_f), b.max.to_a.map(&:to_f)] }
      todo = bnd.select { |_, bs| mn, mx = bs[0]; near.any? { |nmn, nmx| (0..2).all? { |i| mn[i] <= nmx[i] + eps && mx[i] >= nmn[i] - eps } } }
    end
    plates = []
    pwalk = lambda do |es, t|
      es.grep(Sketchup::Group).each do |g|
        tg = t * g.transformation
        if g.get_attribute("hm", "slab") then plates << [g, tg]
        elsif g.get_attribute("hm", "box").nil? then pwalk.(g.entities, tg)   # a plain wrapper group
        end
      end
    end
    colls.each { |c| pwalk.(c, IDENTITY) }
    cover = plates.map do |g, t|
      d = slab_def(g)
      cells = slab_cells(d[:rects], d[:holes]).map do |x0, y0, x1, y1|
        a = pt(x0, y0, d[:z0]).transform(t).to_a.map(&:to_f); b = pt(x1, y1, d[:z1]).transform(t).to_a.map(&:to_f)
        [(0..2).map { |i| [a[i], b[i]].min }, (0..2).map { |i| [a[i], b[i]].max }]
      end
      [g, cells]
    end
    seam_pass(bnd, todo, {}, cover) { |g| capture_paint(g) }
  end

  # The same clean-up for plates made by HM.slab (floor finishes, facings): plates of the same
  # material that meet flush read as one surface, with no line and no hairline between them, and
  # each stays its own named group with its own bounds. Lines stay where the material changes and
  # along walls. Takes every HM.slab group inside +ents+, including those nested in named groups
  # (a riser facing inside "Escalera"); walls, slabs and other boxes are not touched and do not count
  # as neighbours. Plates are rebuilt from their stored outline first, so the pass is repeatable:
  # run it after adding, changing or removing plates. Returns the number of hidden edge stretches.
  def self.clean_plates(ents = container("Estructura"))
    found = []
    walk = lambda do |es, t|
      es.grep(Sketchup::Group).each do |g|
        tg = t * g.transformation
        if g.get_attribute("hm", "slab") then found << [g, tg]
        elsif g.get_attribute("hm", "box").nil? then walk.(g.entities, tg)   # a plain wrapper group
        end
      end
    end
    walk.(ents, IDENTITY)
    bnd = found.map do |g, t|
      d = slab_def(g)
      cells = slab_cells(d[:rects], d[:holes]).map do |x0, y0, x1, y1|
        a = pt(x0, y0, d[:z0]).transform(t).to_a.map(&:to_f); b = pt(x1, y1, d[:z1]).transform(t).to_a.map(&:to_f)
        [(0..2).map { |i| [a[i], b[i]].min }, (0..2).map { |i| [a[i], b[i]].max }]
      end
      [g, cells]
    end
    world = {}; found.each { |g, t| world[g] = t }
    seam_pass(bnd, bnd, world) { |g| g }
  end

  # Shared core of clean_seams and clean_plates.
  #   bnd:  [[group, [[min, max], ...]], ...] every solid that counts, as world boxes (inches)
  #   todo: the subset to rebuild and redo; the block runs once per group before its skin is rebuilt
  #   world: group -> world transformation, for groups nested in wrappers (default: the group's own)
  #   cover: [[group, [[min, max], ...]], ...] solids that only count when deciding which edges are
  #          hidden (floor plates under clean_seams); never rebuilt, never buried against, never paired
  def self.seam_pass(bnd, todo, world = {}, cover = [])
    eps = 1.mm.to_f
    todo.each { |g, _| yield g }
    boxes_of = {}; bnd.each { |g, bs| boxes_of[g] = bs }
    iscov = {}; cover.each { |g, bs| boxes_of[g] = bs; iscov[g] = true }
    flat = bnd.flat_map { |g, bs| bs.map { |mn, mx| [g, mn, mx] } }
    flat_c = flat + cover.flat_map { |g, bs| bs.map { |mn, mx| [g, mn, mx] } }
    tr = lambda { |g| world[g] || g.transformation }
    grid = lambda do |vals|
      out = []
      vals.sort.each { |c| out << c if out.empty? || c > out.last + eps / 2 }
      out
    end

    # material a solid shows on its side in world plane (axis ax, facing sg, coordinate cw); nil if it has no side there
    pcache = {}
    matname = lambda do |g, ax, sg, cw|
      next nil unless boxes_of[g].any? { |mn, mx| ((sg > 0 ? mx[ax] : mn[ax]) - cw).abs < eps / 10 }
      pl = pcache[g] ||= begin
        list = (g.get_attribute("hm", "paint") || []).to_a.map { |s| a, c, n = s.split("|", 3); [a.to_i, c.to_i, n] }
        g.entities.grep(Sketchup::Face).each do |f|      # boxes never reboxed carry paint on faces only
          next unless f.material && f.material.name != BURIED
          next if f.get_attribute("hm", "patch")         # a paint_patch rectangle is not the plane's paint
          n = f.normal.to_a; a = (0..2).find { |i| n[i].abs > 0.9999 } or next
          list << [a, (f.vertices[0].position.to_a[a].to_f * 254).round, f.material.name]
        end
        list
      end
      w = [0.0, 0.0, 0.0]; w[ax] = cw
      lc = (Geom::Point3d.new(w).transform(tr.(g).inverse).to_a[ax].to_f * 254).round
      hit = pl.find { |a, c, _| a == ax && (c - lc).abs <= 1 }
      hit ? hit[2] : (g.material ? g.material.name : "")
    end

    # stretches of the axis-aligned line through world point p along axis ea, from lo to hi:
    # [[c0, c1, hide?, [[ga, gb], ...] pairs of solids meeting flush there], ...]
    # with_cover: count the cover solids too (edge hiding); false for finding cross-container pairs,
    # so cover never changes which faces are buried
    segs_for = lambda do |p, ea, lo, hi, with_cover = true|
      u, v = [0, 1, 2] - [ea]
      nb = (with_cover ? flat_c : flat).select do |_, mn, mx|
        mn[u] <= p[u] + eps && mx[u] >= p[u] - eps && mn[v] <= p[v] + eps && mx[v] >= p[v] - eps && mn[ea] < hi && mx[ea] > lo
      end
      cuts = [lo]
      nb.flat_map { |_, mn, mx| [mn[ea], mx[ea]] }.sort.each { |c| cuts << c if c > cuts.last + eps / 2 && c < hi - eps / 2 }
      cuts << hi
      cuts.each_cons(2).map do |c0, c1|
        mid = (c0 + c1) / 2.0
        occ = {}
        [-1, 1].each do |su|
          [-1, 1].each do |sv|
            pu = p[u] + su * eps; pv = p[v] + sv * eps
            occ[[su, sv]] = nb.select { |_, mn, mx| mn[u] < pu && mx[u] > pu && mn[v] < pv && mx[v] > pv && mn[ea] < mid && mx[ea] > mid }.map(&:first).uniq
          end
        end
        full = occ.reject { |_, gs| gs.empty? }.keys
        hide = full.size == 4
        pairs = []
        if full.size == 2
          fa, fb = full
          key = if fa[0] == fb[0] then [u, -fa[0], p[u]]
                elsif fa[1] == fb[1] then [v, -fa[1], p[v]]
                end
          if key
            occ[fa].each do |ga|
              ma = matname.(ga, *key) or next
              occ[fb].each do |gb|
                next unless matname.(gb, *key) == ma
                hide = true
                pairs << [ga, gb] if ga != gb && !iscov[ga] && !iscov[gb]
              end
            end
          end
        end
        [c0, c1, hide, pairs]
      end
    end

    # 0. pairs of solids in different containers that meet in a hidden flush joint
    cross = {}
    todo.each do |g, bs|
      bs.each do |mn, mx|
        (0..2).each do |ea|
          u, v = [0, 1, 2] - [ea]
          [mn[u], mx[u]].each do |cu|
            [mn[v], mx[v]].each do |cv|
              p = [0.0, 0.0, 0.0]; p[u] = cu; p[v] = cv
              segs_for.(p, ea, mn[ea], mx[ea], false).each do |_, _, hide, pairs|
                next unless hide
                pairs.each { |ga, gb| cross[[ga.entityID, gb.entityID]] = cross[[gb.entityID, ga.entityID]] = true if ga.parent != gb.parent }
              end
            end
          end
        end
      end
    end

    # 1. rebuild each solid's skin, giving the parts that lie against a neighbour the fully
    #    transparent BURIED material. Such a face draws nothing, so it cannot show through a joint,
    #    but it is still a face: the group stays a closed solid and SketchUp fills it when a section
    #    plane cuts it. (Erased or hidden faces do not count for the fill: SketchUp only bridges a
    #    single straight gap, so a piece buried on two adjacent sides is left open and you look down
    #    into it.) Every face is laid on one grid shared by all sides of the solid, so neighbouring
    #    faces always share whole edges (nothing depends on SketchUp welding overlapping edges);
    #    coplanar cells of the same kind are then merged.
    bur = mat(BURIED, [128, 128, 128], 0.0)
    todo.each do |g, bs|
      t = tr.(g); ti = t.inverse
      coords = (0..2).map { |i| bs.flat_map { |mn, mx| [mn[i], mx[i]] } }
      contacts = []
      flat.each do |h, hmn, hmx|
        next if h == g
        next unless h.parent == g.parent || cross[[g.entityID, h.entityID]] || !world.empty?
        bs.each do |mn, mx|
          (0..2).each do |ax|
            u, v = [0, 1, 2] - [ax]
            [[-1, mn[ax], hmx[ax]], [1, mx[ax], hmn[ax]]].each do |sg, c, hc|
              next unless (hc - c).abs < eps / 10
              u0 = [mn[u], hmn[u]].max; u1 = [mx[u], hmx[u]].min
              v0 = [mn[v], hmn[v]].max; v1 = [mx[v], hmx[v]].min
              next unless u1 - u0 > eps / 2 && v1 - v0 > eps / 2
              contacts << [ax, sg, c, u0, u1, v0, v1]
              coords[u] << u0 << u1; coords[v] << v0 << v1
            end
          end
        end
      end
      coords = coords.map { |cs| grid.(cs) }
      inside = lambda { |q| bs.any? { |mn, mx| (0..2).all? { |i| q[i] > mn[i] && q[i] < mx[i] } } }
      ge = g.entities
      ge.erase_entities(ge.to_a)
      (0..2).each do |ax|
        u, v = [0, 1, 2] - [ax]
        coords[ax].each do |c|
          coords[u].each_cons(2) do |ua, ub|
            coords[v].each_cons(2) do |va, vb|
              q = [0.0, 0.0, 0.0]; q[u] = (ua + ub) / 2.0; q[v] = (va + vb) / 2.0
              q[ax] = c - eps / 4; below = inside.(q)
              q[ax] = c + eps / 4; above = inside.(q)
              next if below == above
              sg = below ? 1 : -1
              buried = contacts.any? { |a, s, cc, u0, u1, v0, v1| a == ax && s == sg && (cc - c).abs < eps / 10 && q[u] > u0 && q[u] < u1 && q[v] > v0 && q[v] < v1 }
              pts = [[ua, va], [ub, va], [ub, vb], [ua, vb]].map do |pu, pv|
                w = [0.0, 0.0, 0.0]; w[ax] = c; w[u] = pu; w[v] = pv
                Geom::Point3d.new(w).transform(ti)
              end
              nf = ge.add_face(pts)
              nf.reverse! if nf.normal.transform(t).to_a[ax] * sg < 0
              pm = matname.(g, ax, sg, c)
              nf.material = model.materials[pm] if pm && pm != (g.material ? g.material.name : "")
              nf.material = nf.back_material = bur if buried
            end
          end
        end
      end
      ge.erase_entities(ge.grep(Sketchup::Edge).select do |e|
        fa, fb = e.faces
        e.faces.size == 2 && fa.normal.samedirection?(fb.normal) && fa.material == fb.material
      end)
      # A solid with buried sides would otherwise measure smaller than it is (and one that is wholly
      # buried would be deleted as an empty group): pin its extents with hidden guide points.
      lo = (0..2).map { |i| bs.map { |mn, _| mn[i] }.min }; hi = (0..2).map { |i| bs.map { |_, mx| mx[i] }.max }
      have = Geom::BoundingBox.new
      ge.grep(Sketchup::Edge).each { |e| have.add(e.start.position.transform(t), e.end.position.transform(t)) }
      short = have.empty? || (0..2).any? { |i| (have.min.to_a[i].to_f - lo[i]).abs > eps / 10 || (have.max.to_a[i].to_f - hi[i]).abs > eps / 10 }
      [lo, hi].each { |q| ge.add_cpoint(Geom::Point3d.new(q).transform(ti)).hidden = true } if short
    end

    # 2. hide seam and buried edge stretches
    hidden = 0
    todo.each do |g, _|
      t = tr.(g); ti = t.inverse
      g.entities.grep(Sketchup::Edge).each do |e|
        next if e.deleted?
        p = e.start.position.transform(t).to_a.map(&:to_f); q = e.end.position.transform(t).to_a.map(&:to_f)
        d = (0..2).select { |i| (p[i] - q[i]).abs > eps / 10 }
        next unless d.size == 1
        ea = d[0]
        lo, hi = [p[ea], q[ea]].minmax
        segs = segs_for.(p, ea, lo, hi)
        next unless segs.any? { |sg| sg[2] }
        parts = [e]
        segs.each_cons(2) do |s0, s1|
          next if s0[2] == s1[2]
          w = p.dup; w[ea] = s1[0]
          lp = Geom::Point3d.new(w).transform(ti)
          tgt = parts.find do |x|
            d1 = x.start.position.distance(lp).to_f; d2 = x.end.position.distance(lp).to_f
            d1 > eps / 2 && d2 > eps / 2 && (d1 + d2 - x.length.to_f).abs < eps / 10
          end
          parts << tgt.split(lp) if tgt
        end
        parts.each do |x|
          c = Geom.linear_combination(0.5, x.start.position, 0.5, x.end.position).transform(t).to_a[ea].to_f
          sg = segs.find { |c0, c1, _| c >= c0 && c <= c1 }
          if sg && sg[2]
            x.hidden = true
            hidden += 1
          end
        end
      end
    end
    todo.each { |g, _| reapply_patches(g) }   # skins were rebuilt: put HM.paint_patch rectangles back
    hidden
  end

  # Flat plate as ONE group: the union of axis-aligned rectangles, minus +holes+, from z0 to z1.
  # For an L-shaped worktop, a floor finish with its thresholds, a top with a cut-out, a facing.
  #   rects, holes: [[x0, y0, x1, y1], ...] in mm. Touching rectangles merge with no line between them.
  # The group is not an HM.box, so clean_seams leaves it alone; its outline is stored on the group,
  # so clean_plates can join it to flush neighbours of the same material. Returns the group.
  def self.slab(ents, rects, z0, z1, mt = nil, name = nil, holes: [])
    z0, z1 = [z0, z1].minmax
    norm = lambda { |r| x0, y0, x1, y1 = r; [[x0, x1].min, [y0, y1].min, [x0, x1].max, [y0, y1].max] }
    rects = rects.map(&norm); holes = holes.map(&norm)
    g = ents.add_group
    slab_fill(g.entities, rects, holes, z0, z1)
    g.material = mt if mt
    g.name = name if name
    g.set_attribute("hm", "box", false)   # a one-rectangle slab has six faces but is not seam-cleaned
    g.set_attribute("hm", "slab", (rects.flatten + [nil] + holes.flatten + [nil, z0, z1]).map { |x| x.nil? ? "|" : x.to_f.to_s }.join(" "))
    g
  end

  # Outline stored by HM.slab: {rects:, holes:, z0:, z1:} in mm, in the group's own coordinates.
  def self.slab_def(g)
    a, b, c = g.get_attribute("hm", "slab").split("|").map { |s| s.split.map(&:to_f) }
    { rects: a.each_slice(4).to_a, holes: b.each_slice(4).to_a, z0: c[0], z1: c[1] }
  end

  # The plate's footprint as non-overlapping rectangles (grid cells inside a rect and outside every hole).
  def self.slab_cells(rects, holes)
    xs = (rects + holes).flat_map { |r| [r[0], r[2]] }.uniq.sort
    ys = (rects + holes).flat_map { |r| [r[1], r[3]] }.uniq.sort
    cells = []
    xs.each_cons(2) do |xa, xb|
      ys.each_cons(2) do |ya, yb|
        cx = (xa + xb) / 2.0; cy = (ya + yb) / 2.0
        inside = lambda { |r| cx > r[0] && cx < r[2] && cy > r[1] && cy < r[3] }
        cells << [xa, ya, xb, yb] if rects.any?(&inside) && holes.none?(&inside)
      end
    end
    cells
  end

  def self.slab_fill(ge, rects, holes, z0, z1)
    slab_cells(rects, holes).each { |xa, ya, xb, yb| ge.add_face(pt(xa, ya, z0), pt(xb, ya, z0), pt(xb, yb, z0), pt(xa, yb, z0)) }
    ge.erase_entities(ge.grep(Sketchup::Edge).select { |e| e.faces.size == 2 })
    ge.grep(Sketchup::Face).each do |f|
      f.reverse! if f.normal.z < 0
      f.pushpull((z1 - z0).mm)
    end
    # drop the lines left between coplanar faces (grid joints on the sides)
    ge.erase_entities(ge.grep(Sketchup::Edge).select { |e| e.faces.size == 2 && e.faces[0].normal.parallel?(e.faces[1].normal) })
  end

  # Change the outline of an existing HM.slab group (add a strip to a floor plate) and rebuild it.
  # rects / holes: [[x0, y0, x1, y1], ...] mm in the group's own axes; z0, z1 are kept. Run
  # clean_plates (and clean_seams, which counts plates as edge cover) afterwards. Returns the group.
  def self.set_slab(g, rects, holes = nil)
    d = slab_def(g)
    holes ||= d[:holes]
    norm = lambda { |r| x0, y0, x1, y1 = r; [[x0, x1].min, [y0, y1].min, [x0, x1].max, [y0, y1].max] }
    rects = rects.map(&norm); holes = holes.map(&norm)
    g.set_attribute("hm", "slab", (rects.flatten + [nil] + holes.flatten + [nil, d[:z0], d[:z1]]).map { |x| x.nil? ? "|" : x.to_f.to_s }.join(" "))
    reslab(g)
  end

  # Change the levels of an existing HM.slab group (a 300 slab on grade becomes a 100 one) and
  # rebuild it. z0, z1 are mm in the group's own axes; rects and holes are kept. Run clean_plates
  # (and clean_seams) afterwards where the model is seam-cleaned. Returns the group.
  def self.set_slab_z(g, z0, z1)
    d = slab_def(g)
    z0, z1 = [z0, z1].minmax
    g.set_attribute("hm", "slab", (d[:rects].flatten + [nil] + d[:holes].flatten + [nil, z0, z1]).map { |x| x.nil? ? "|" : x.to_f.to_s }.join(" "))
    reslab(g)
  end

  # Put an HM.slab group back to its plain state from its stored outline (whole faces, visible edges).
  def self.reslab(g)
    d = slab_def(g)
    g.entities.erase_entities(g.entities.to_a)
    slab_fill(g.entities, d[:rects], d[:holes], d[:z0], d[:z1])
    reapply_patches(g)
    g
  end

  # Paint the side faces of an HM.slab's holes (a roof deck's hatch and skylight shafts) with +mt+,
  # leaving the outer sides and top alone. Returns the number of faces painted.
  def self.paint_slab_holes(g, mt)
    d = slab_def(g)
    tol = 0.5
    n = 0
    g.entities.grep(Sketchup::Face).each do |f|
      next if f.normal.z.abs > 0.01
      c = f.bounds.center
      cx = c.x.to_mm; cy = c.y.to_mm
      next unless d[:holes].any? { |h| cx > h[0] - tol && cx < h[2] + tol && cy > h[1] - tol && cy < h[3] + tol }
      f.material = mt
      n += 1
    end
    n
  end

  # Round tube swept along a polyline, as one group: mitred at every bend, flat caps at both ends,
  # smooth along its length. pts: [[x, y, z], ...] centreline in mm; dia in mm. Two points make a
  # plain cylinder (a rosette, a pin).
  #   cut0 / cut1: optional normal [x, y, z] of the plane the first / last cap lies in (through the
  #   end point), instead of square to the tube: [1, 0, 0] gives a plumb cut on a vertical face
  #   x = const, so a sloping cable ends exactly on a rafter face. Returns the group.
  def self.tube(ents, pts, dia, mt = nil, name = nil, segs = 16, cut0: nil, cut1: nil)
    ps = pts.map { |p| pt(*p) }
    dirs = ps.each_cons(2).map { |a, b| (b - a).normalize }
    r = (dia / 2.0).mm
    d0 = dirs[0]
    ux = d0.parallel?(Z_AXIS) ? X_AXIS : (d0 * Z_AXIS).normalize
    uy = (d0 * ux).normalize
    ring = (0...segs).map do |i|
      a = 2 * Math::PI * i / segs
      ps[0].offset(ux, r * Math.cos(a)).offset(uy, r * Math.sin(a))
    end
    ring = ring.map { |q| Geom.intersect_line_plane([q, d0], [ps[0], Geom::Vector3d.new(*cut0)]) } if cut0
    rings = [ring]
    dirs.each_with_index do |d, i|
      nxt = dirs[i + 1]
      n = nxt ? (d + nxt).normalize : (cut1 ? Geom::Vector3d.new(*cut1) : d)   # mitre at a bend; square (or cut1) at the end
      plane = [ps[i + 1], n]
      ring = ring.map { |q| Geom.intersect_line_plane([q, d], plane) }
      rings << ring
    end
    g = ents.add_group
    ge = g.entities
    rings.each_cons(2).with_index do |(ra, rb), k|
      axis = [ps[k], dirs[k]]
      segs.times do |i|
        j = (i + 1) % segs
        f = ge.add_face(ra[i], ra[j], rb[j], rb[i])
        c = f.bounds.center
        f.reverse! if f.normal.dot(c - c.project_to_line(axis)) < 0
      end
    end
    ge.grep(Sketchup::Edge).each do |e|
      v = e.line[1]
      next unless dirs.any? { |d| v.parallel?(d) } && rings.none? { |rg| rg.any? { |q| q == e.start.position } && rg.any? { |q| q == e.end.position } }
      e.soft = true; e.smooth = true
    end
    c0 = ge.add_face(rings.first); c0.reverse! if c0.normal.dot(dirs.first) > 0
    c1 = ge.add_face(rings.last);  c1.reverse! if c1.normal.dot(dirs.last) < 0
    g.material = mt if mt
    g.name = name if name
    g.set_attribute("hm", "box", false)
    g
  end

  # Vertical prism: the plan polygon +pts+ ([[x, y], ...] mm, any winding) from z0 to z1, as its own
  # group. For shapes HM.box cannot make: a spiral tread, a landing plate, a post turned 45 degrees.
  # Not an HM.box (hm box = false), so clean_seams leaves it alone. Returns the group.
  def self.prism(ents, pts, z0, z1, mt = nil, name = nil)
    z0, z1 = [z0, z1].minmax
    g = ents.add_group
    f = g.entities.add_face(pts.map { |x, y| pt(x, y, z0) })
    f.reverse! if f.normal.z < 0
    f.pushpull((z1 - z0).mm)
    g.material = mt if mt
    g.name = name if name
    g.set_attribute("hm", "box", false)
    g
  end

  # Annular sector prism about centre cx, cy: radii r0 -> r1, angles a0 -> a1 in degrees
  # (counter-clockwise from +x), z0 -> z1. The arcs are drawn with a point every <= +step+ degrees.
  # A spiral stair tread. Returns the group (see HM.prism).
  def self.sector(ents, cx, cy, r0, r1, a0, a1, z0, z1, mt = nil, name = nil, step = 3.0)
    n = [((a1 - a0).abs / step).ceil, 1].max
    angs = (0..n).map { |i| (a0 + (a1 - a0) * i / n.to_f).degrees }
    outer = angs.map { |a| [cx + r1 * Math.cos(a), cy + r1 * Math.sin(a)] }
    inner = r0 > 0 ? angs.reverse.map { |a| [cx + r0 * Math.cos(a), cy + r0 * Math.sin(a)] } : [[cx, cy]]
    prism(ents, outer + inner, z0, z1, mt, name)
  end

  # Straight extrusion of a flat profile: +profile+ is a planar polygon [[x, y, z], ...] in mm and
  # the solid runs from it along +vec+ [dx, dy, dz] mm. For a beam or rafter with cut ends (profile
  # = its side elevation, vec = its width) or a knee brace at 45 degrees. hm box = false.
  def self.extrude(ents, profile, vec, mt = nil, name = nil)
    g = ents.add_group
    f = g.entities.add_face(profile.map { |p| pt(*p) })
    v = Geom::Vector3d.new(*vec.map { |c| c.mm })
    f.reverse! if f.normal.dot(v) < 0
    f.pushpull(v.length)
    g.material = mt if mt
    g.name = name if name
    g.set_attribute("hm", "box", false)
    g
  end

  # Placa vertical en el plano XZ extruida de y0 a y1: +outline+ es el contorno [[x, z], ...] mm y
  # +holes+ una lista de contornos interiores (vanos que no tocan el borde; un vano que llega al borde
  # va como muesca del contorno). Para hastiales triangulares, muros divisorios recortados por un
  # faldón inclinado. hm box = false. Devuelve el grupo.
  def self.yplate(ents, outline, holes, y0, y1, mt = nil, name = nil)
    y0, y1 = [y0, y1].minmax
    g = ents.add_group
    ge = g.entities
    ge.add_face(outline.map { |x, z| pt(x, y0, z) })
    holes.each do |h|
      hf = ge.add_face(h.map { |x, z| pt(x, y0, z) })
      hf.erase! if hf && hf.valid?
    end
    f = ge.grep(Sketchup::Face).max_by(&:area)
    f.reverse! if f.normal.y < 0
    f.pushpull((y1 - y0).mm)
    g.material = mt if mt
    g.name = name if name
    g.set_attribute("hm", "box", false)
    g
  end

  # Named wrapper group for an assembly of small parts inside a seam container (a stair, a
  # balustrade, a pergola): marked hm box = false so neither clean_seams nor clean_plates treats
  # it or looks inside it. Returns the group.
  def self.assembly(ents, name)
    g = named_group(ents, name)
    g.set_attribute("hm", "box", false)
    g
  end

  # Barrotes cuadrados de +w+ a cada +pitch+ (a ejes) a lo largo de un barandal, como cajas en +ents+.
  #   axis :x / :y  dirección del barandal; a0..a1 su tramo; b = su eje en la otra dirección (mm)
  #   z0, z1        pie y remate de cada barrote: un número, o una lambda { |a| z } evaluada en el
  #                 centro del barrote (barrotes que nacen de cada huella, remate bajo un pasamanos inclinado)
  #   start:        centro del primer barrote; por omisión el juego queda centrado en a0..a1. Para que
  #                 ningún barrote monte un peralte, elige un inicio que libre las narices.
  # Los barrotes que no caben enteros en a0..a1 no se dibujan. Devuelve los grupos.
  def self.balusters(ents, axis, a0, a1, b, w, pitch, z0, z1, mt = nil, name = nil, start: nil)
    a0, a1 = [a0, a1].minmax
    n = ((a1 - a0 - w) / pitch.to_f).floor + 1
    first = start || a0 + (a1 - a0 - (n - 1) * pitch) / 2.0
    zv = lambda { |z, a| z.respond_to?(:call) ? z.call(a) : z }
    out = []
    c = first
    while c + w / 2.0 <= a1 + 0.01
      if c - w / 2.0 >= a0 - 0.01
        lo, hi = zv.(z0, c), zv.(z1, c)
        g = axis == :x ? box(ents, c - w / 2.0, b - w / 2.0, lo, c + w / 2.0, b + w / 2.0, hi, mt, name) :
                         box(ents, b - w / 2.0, c - w / 2.0, lo, b + w / 2.0, c + w / 2.0, hi, mt, name)
        out << g if g
      end
      c += pitch
    end
    out
  end

  # Open-topped rectangular bowl as one closed solid (an undermount sink, a recessed basin).
  #   x0,y0 -> x1,y1  the INSIDE of the bowl; z_top its rim; depth the inside depth below the rim
  #   wall            thickness of the four walls and of the base, added outside and below
  # Bounds: x0-wall, y0-wall, z_top-depth-wall -> x1+wall, y1+wall, z_top. Returns the group.
  def self.basin(ents, x0, y0, x1, y1, z_top, depth, wall, mt = nil, name = nil)
    x0, x1 = [x0, x1].minmax; y0, y1 = [y0, y1].minmax
    zb = z_top - depth - wall
    g = ents.add_group
    ge = g.entities
    f = ge.add_face(pt(x0 - wall, y0 - wall, zb), pt(x1 + wall, y0 - wall, zb), pt(x1 + wall, y1 + wall, zb), pt(x0 - wall, y1 + wall, zb))
    f.reverse! if f.normal.z < 0
    f.pushpull((depth + wall).mm)
    inner = ge.add_face(pt(x0, y0, z_top), pt(x1, y0, z_top), pt(x1, y1, z_top), pt(x0, y1, z_top))
    inner.reverse! if inner.normal.z < 0
    inner.pushpull(-depth.mm)
    g.material = mt if mt
    g.name = name if name
    g.set_attribute("hm", "box", false)
    g
  end

  # Rebuild an existing group as one closed solid: the box x0,y0,z0 -> x1,y1,z1 with rectangular
  # cuts from its top face, each [hx0, hy0, hx1, hy1, hz0] going down to hz0 (hz0 <= z0 cuts a hole
  # right through). World mm. The group keeps its name, material, tags and other attributes; its
  # "hm" box flag is set false, because a cut box is no longer one clean_seams can rebuild. Use it
  # for pieces outside SEAM_CONTAINERS (a carcass making room for a sink bowl). Returns the group.
  def self.recut(g, x0, y0, z0, x1, y1, z1, cuts = [])
    ti = g.transformation.inverse
    lp = lambda { |x, y, z| pt(x, y, z).transform(ti) }
    ents = g.entities
    ents.erase_entities(ents.to_a)
    x0, x1 = [x0, x1].minmax; y0, y1 = [y0, y1].minmax; z0, z1 = [z0, z1].minmax
    f = ents.add_face(lp.(x0, y0, z0), lp.(x1, y0, z0), lp.(x1, y1, z0), lp.(x0, y1, z0))
    f.reverse! if f.normal.transform(g.transformation).z < 0
    f.pushpull((z1 - z0).mm)
    cuts.each do |hx0, hy0, hx1, hy1, hz0|
      hz0 = [hz0, z0].max
      c = ents.add_face(lp.(hx0, hy0, z1), lp.(hx1, hy0, z1), lp.(hx1, hy1, z1), lp.(hx0, hy1, z1))
      c.reverse! if c.normal.transform(g.transformation).z < 0
      c.pushpull(-(z1 - hz0).mm)
    end
    g.set_attribute("hm", "box", false)
    g
  end

  # Divide la cara +side+ (:west :east :south :north) de una caja HM.box en +n+ frentes iguales con
  # n - 1 líneas verticales: las puertas de un clóset o una alacena en la fase de cajas ("caja Nogal,
  # 3 puertas"). Solo agrega aristas sobre esa cara; los límites no cambian. Para cajas fuera de
  # SEAM_CONTAINERS (clean_seams reconstruye sus cajas y borraría las líneas). Devuelve n - 1.
  def self.fronts(g, side, n)
    ax, sg = SIDES.fetch(side)
    raise "HM.fronts: #{side} no es un lado vertical" if ax == 2
    lb = g.local_bounds
    a = lb.min.to_a.map(&:to_f); b = lb.max.to_a.map(&:to_f)
    c = sg > 0 ? b[ax] : a[ax]
    u = 1 - ax   # eje horizontal de la cara: x en :south / :north, y en :west / :east
    (1...n).each do |i|
      w = a[u] + (b[u] - a[u]) * i / n.to_f
      p0 = [0.0, 0.0, a[2]]; p1 = [0.0, 0.0, b[2]]
      p0[ax] = p1[ax] = c; p0[u] = p1[u] = w
      g.entities.add_line(p0, p1)
    end
    n - 1
  end

  # Turn a placed instance or group about the centre of its bounds: axis :x, :y or :z (world),
  # degrees counter-clockwise seen from the positive end of the axis. For a wall fitting that has
  # to be turned in its own plane (a towel ladder laid on its side). The centre stays put.
  def self.turn(e, axis, deg)
    v = { x: X_AXIS, y: Y_AXIS, z: Z_AXIS }.fetch(axis)
    e.transform!(Geom::Transformation.rotation(e.bounds.center, v, deg.degrees))
    e
  end

  # Replace one material by another everywhere inside a definition, nested groups and components
  # included (faces, back faces, and materials set on nested groups or instances). Every instance
  # of the definition changes. Returns the number of entities repainted.
  def self.repaint(defn, from, to, seen = {})
    return 0 if seen[defn]
    seen[defn] = true
    n = 0
    defn.entities.each do |e|
      if e.is_a?(Sketchup::Face)
        (e.material = to; n += 1) if e.material == from
        (e.back_material = to; n += 1) if e.back_material == from
      elsif e.respond_to?(:definition)
        (e.material = to; n += 1) if e.material == from
        n += repaint(e.definition, from, to, seen)
      end
    end
    n
  end

  # Faceted sphere as one closed solid group (a festoon bulb): centre cx, cy, cz and diameter in mm,
  # +segs+ facets round the equator (segs / 2 bands from pole to pole). hm box = false. Returns the group.
  def self.sphere(ents, cx, cy, cz, dia, mt = nil, name = nil, segs = 16)
    r = dia / 2.0
    bands = [segs / 2, 2].max
    c = [cx, cy, cz]
    ring = lambda do |i|
      th = Math::PI * i / bands                           # 0 at the top pole, PI at the bottom
      (0...segs).map { |j| ph = 2 * Math::PI * j / segs; pt(cx + r * Math.sin(th) * Math.cos(ph), cy + r * Math.sin(th) * Math.sin(ph), cz + r * Math.cos(th)) }
    end
    top = pt(cx, cy, cz + r); bot = pt(cx, cy, cz - r)
    g = ents.add_group
    ge = g.entities
    rings = (1...bands).map { |i| ring.(i) }
    out = lambda do |f|
      next unless f
      ctr = f.bounds.center
      f.reverse! if f.normal.dot(ctr - pt(*c)) < 0
    end
    segs.times do |j|
      k = (j + 1) % segs
      out.(ge.add_face(top, rings.first[j], rings.first[k]))
      out.(ge.add_face(bot, rings.last[k], rings.last[j]))
      rings.each_cons(2) { |ra, rb| out.(ge.add_face(ra[j], rb[j], rb[k], ra[k])) }
    end
    ge.grep(Sketchup::Edge).each { |e| e.soft = true; e.smooth = true }
    g.material = mt if mt
    g.name = name if name
    g.set_attribute("hm", "box", false)
    g
  end

  # Builder tap as a named group of three parts (a vanity tap, schedule B):
  #   Body  vertical cylinder +body_dia+ x +body_h+ standing at x, y on the surface z
  #   Spout horizontal cylinder +spout_dia+ x +spout_len+ from the body axis toward +dir+
  #         (:north, :south, :east, :west), its top flush with the body's top
  #   Lever 15 wide x 60 long x 10 high, centred on top of the body, long side along the spout
  # Returns the group.
  def self.tap(ents, x, y, z, dir, mt = nil, name = nil, body_dia: 40, body_h: 160, spout_dia: 25, spout_len: 130)
    v = { north: [0, 1], south: [0, -1], east: [1, 0], west: [-1, 0] }.fetch(dir)
    g = ents.add_group
    g.name = name if name
    ge = g.entities
    top = z + body_h
    tube(ge, [[x, y, z], [x, y, top]], body_dia, mt, "Cuerpo", 24)
    zs = top - spout_dia / 2.0
    tube(ge, [[x, y, zs], [x + v[0] * spout_len, y + v[1] * spout_len, zs]], spout_dia, mt, "Nariz", 16)
    hx, hy = v[0] != 0 ? [30, 7.5] : [7.5, 30]
    box(ge, x - hx, y - hy, top, x + hx, y + hy, top + 10, mt, "Palanca")
    g.set_attribute("hm", "box", false)
    g
  end

  # Named group inside +ents+ (reused if it already exists); returns the group.
  def self.named_group(ents, name)
    g = ents.grep(Sketchup::Group).find { |e| e.name == name }
    unless g
      g = ents.add_group
      g.name = name
    end
    g
  end

  # Straight stair flight as one box per tread, added to +ents+.
  #   axis :x / :y  direction of travel; a_start = coordinate of the first riser; dir +1 / -1 = way it rises
  #   b0..b1        lane across the flight
  #   z0            level the flight starts from; tread k (1..n) tops out at z0 + rise * k
  #   thick         nil -> each tread is solid down to z0; number -> tread box is that deep below its top
  # Returns the tread groups, lowest first.
  def self.flight(ents, axis, a_start, dir, b0, b1, z0, rise, going, n, thick = nil, mt = nil)
    (1..n).map do |k|
      a_lo = a_start + dir * going * (k - 1)
      a_hi = a_start + dir * going * k
      top  = z0 + rise * k
      bot  = thick ? top - thick : z0
      axis == :x ? box(ents, a_lo, b0, bot, a_hi, b1, top, mt) : box(ents, b0, a_lo, bot, b1, a_hi, top, mt)
    end
  end

  # Flat 3D text centred on (x, y). Bold Arial caps run ~0.9 x h per character:
  # pick h so the label fits the room (docs/gotchas.md).
  # into: an entities collection (e.g. HM.subgroup("Textos", "Textos - Planta alta")); default Textos.
  # box: true adds a white backing (HM.label_box) for text over filled model surfaces.
  # Labels never cast shadows (docs/gotchas.md, "Rótulos").
  def self.label(str, x, y, h = 280, z = 1000, into: nil, box: false)
    g = (into || container("Textos")).add_group
    g.entities.add_3d_text(str, TextAlignCenter, "Arial", true, false, h.mm, 0.0, 0.0, true, 0.0)
    c = g.bounds.center
    g.transform!(Geom::Transformation.translation(Geom::Vector3d.new(x.mm - c.x, y.mm - c.y, z.mm)))
    g.material = m[:label]
    g.casts_shadows = false
    g.entities.grep(Sketchup::Face).each { |f| f.casts_shadows = false }
    label_box(g) if box
    g
  end

  # White backing inside a label group (spec R3f-e): one rectangular face, both sides
  # "Fondo rótulo", the plan rectangle of the text grown +margen+ mm per side, +dz+ mm from the
  # text plane (negative = under it). Call it before anything else is added to the group.
  # A leader drawn in its own group ("... llamada") gets no box. Returns the face.
  def self.label_box(grupo, margen: 40, dz: -5)
    b = grupo.definition.bounds   # local: the group is only translated
    x0 = b.min.x.to_mm - margen; x1 = b.max.x.to_mm + margen
    y0 = b.min.y.to_mm - margen; y1 = b.max.y.to_mm + margen
    z  = b.min.z.to_mm + dz
    f = grupo.entities.add_face(pt(x0,y0,z), pt(x1,y0,z), pt(x1,y1,z), pt(x0,y1,z))
    f.reverse! if f.normal.z < 0
    f.material = f.back_material = m[:lbox]
    f.casts_shadows = false
    f
  end

  # Plan clearance of a rectangle (label box) against drawn geometry (spec R3f-e rótulos).
  # rect = [x0, y0, x1, y1] mm; only edges inside the z slab z0..z1 count (clipped to it), projected
  # to XY. Hidden entities and entities on +skip_tags+ are ignored, as are the groups whose
  # persistent ids are in +exclude+ (and everything inside them). Returns
  # [[path, gap_mm], ...] sorted by gap, nearest +top+, for owners within +radius+ mm;
  # gap 0 means an edge crosses or lies inside the rectangle.
  def self.plan_clearance(rect, z0, z1, exclude: [], skip_tags: [], radius: 400, top: 10)
    x0, y0, x1, y1 = rect.map(&:to_f)
    zl = z0.to_f; zh = z1.to_f
    inside = ->(p) { p[0] >= x0 && p[0] <= x1 && p[1] >= y0 && p[1] <= y1 }
    pd = lambda do |p|  # point to rect
      dx = [x0 - p[0], 0, p[0] - x1].max; dy = [y0 - p[1], 0, p[1] - y1].max
      Math.hypot(dx, dy)
    end
    sd = lambda do |a, b, p|  # point to segment
      vx = b[0] - a[0]; vy = b[1] - a[1]; l2 = vx * vx + vy * vy
      t = l2 < 1e-9 ? 0 : [[((p[0] - a[0]) * vx + (p[1] - a[1]) * vy) / l2, 0].max, 1].min
      Math.hypot(a[0] + t * vx - p[0], a[1] + t * vy - p[1])
    end
    cross = lambda do |a, b, c, d|
      o = ->(p, q, r) { (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0]) }
      o1 = o.(a, b, c); o2 = o.(a, b, d); o3 = o.(c, d, a); o4 = o.(c, d, b)
      (o1 * o2 <= 0) && (o3 * o4 <= 0)
    end
    corners = [[x0, y0], [x1, y0], [x1, y1], [x0, y1]]
    seg_gap = lambda do |a, b|
      return 0.0 if inside.(a) || inside.(b)
      return 0.0 if corners.each_with_index.any? { |c, i| cross.(a, b, c, corners[(i + 1) % 4]) }
      [pd.(a), pd.(b), *corners.map { |c| sd.(a, b, c) }].min
    end
    best = {}
    walk = lambda do |ents, tr, path|
      ents.each do |e|
        next if e.respond_to?(:hidden?) && e.hidden?
        next if e.layer && skip_tags.include?(e.layer.name)
        if e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
          next if exclude.include?(e.persistent_id)
          b = e.bounds
          pts = (0..7).map { |i| b.corner(i).transform(tr) }
          bx0, bx1 = pts.map { |p| p.x.to_mm }.minmax; by0, by1 = pts.map { |p| p.y.to_mm }.minmax
          bz0, bz1 = pts.map { |p| p.z.to_mm }.minmax
          next if bz1 < zl || bz0 > zh
          next if bx0 > x1 + radius || bx1 < x0 - radius || by0 > y1 + radius || by1 < y0 - radius
          n = e.name.to_s.empty? ? e.definition.name : e.name
          walk.call(e.definition.entities, tr * e.transformation, path + "/" + n)
        elsif e.is_a?(Sketchup::Edge)
          a = e.start.position.transform(tr); c = e.end.position.transform(tr)
          az = a.z.to_mm; cz = c.z.to_mm
          lo, hi = [az, cz].minmax
          next if hi < zl || lo > zh
          pa = [a.x.to_mm, a.y.to_mm]; pc = [c.x.to_mm, c.y.to_mm]
          if (cz - az).abs > 1e-6  # clip to the slab
            ta = [[(zl - az) / (cz - az), (zh - az) / (cz - az)].min, 0].max
            tb = [[(zl - az) / (cz - az), (zh - az) / (cz - az)].max, 1].min
            q = ->(t) { [pa[0] + t * (pc[0] - pa[0]), pa[1] + t * (pc[1] - pa[1])] }
            pa, pc = q.(ta), q.(tb)
          end
          g = seg_gap.(pa, pc)
          best[path] = g if g <= radius && (best[path].nil? || g < best[path])
        end
      end
    end
    walk.call(model.entities, Geom::Transformation.new, "")
    best.sort_by { |_, g| g }.first(top).map { |p, g| [p, g.round(1)] }
  end

  # ---- components --------------------------------------------------------
  # Load a 3D Warehouse .skp as definition "WH <key>". s21/s22 files need allow_newer.
  def self.load_component(path, key = File.basename(path, ".skp"))
    existing = model.definitions["WH #{key}"]
    return existing if existing
    d = model.definitions.load(path, allow_newer: true)
    d.name = "WH #{key}"
    d
  end

  # Vetting report for a 3D Warehouse file (docs/warehouse.md step 4): bounds in mm, face
  # count with nested instances multiplied out, faces carrying an alpha-textured material
  # (leaf cards), face-camera parts (2D cutouts) and the nested definition names.
  # With +imgdir+ it also writes two 3/4 views at a known camera so the front can be read:
  #   <key>_se.png  camera south-east: left side of the object is -Y, right side is +X
  #   <key>_nw.png  camera north-west: left side is +Y, right side is -X
  # Images are skipped above +alpha_max+ alpha faces (docs/gotchas.md: leaf cards hang the GPU).
  def self.vet(path, imgdir = nil, px = 420, alpha_max = 150)
    key = File.basename(path, ".skp")
    d = load_component(path, key)
    memo = {}
    walk = lambda do |defn, inh|
      memo[[defn, inh]] ||= begin
        f = a = 0
        defn.entities.each do |e|
          case e
          when Sketchup::Face
            f += 1
            mt = e.material || e.back_material
            al = mt ? (mt.texture && mt.use_alpha? && mt.alpha >= 0.99) : inh
            a += 1 if al
          when Sketchup::Group, Sketchup::ComponentInstance
            mt = e.material
            al = mt ? (mt.texture && mt.use_alpha? && mt.alpha >= 0.99 ? true : false) : inh
            cf, ca = walk.call(e.definition, al)
            f += cf; a += ca
          end
        end
        [f, a]
      end
    end
    faces, alpha = walk.call(d, false)
    nested = memo.keys.map(&:first).uniq - [d]
    b = d.bounds
    r = { key: key, kb: (File.size(path) / 1024.0).round,
          size: [b.width, b.height, b.depth].map { |v| v.to_mm.round },
          min: b.min.to_a.map { |v| v.to_mm.round },
          faces: faces, alpha_faces: alpha,
          top: d.entities.grep(Sketchup::ComponentInstance).size + d.entities.grep(Sketchup::Group).size,
          top_faces: d.entities.grep(Sketchup::Face).size,
          face_me: nested.count { |n| n.behavior.always_face_camera? },
          nested: nested.reject(&:group?).map(&:name).first(12) }
    if imgdir && alpha <= alpha_max
      inst = model.entities.add_instance(d, IDENTITY)
      v = model.active_view
      c = inst.bounds.center
      rad = [inst.bounds.diagonal, 1.mm].max
      { "se" => [1, -1, 0.6], "nw" => [-1, 1, 0.6] }.each do |tag, dir|
        eye = c.offset(Geom::Vector3d.new(*dir), rad * 1.9)   # whole object in a square frame at 35 deg
        v.camera = Sketchup::Camera.new(eye, c, Z_AXIS, true, 35.0)
        v.write_image(filename: File.join(imgdir, "#{key}_#{tag}.png"), width: px, height: px, antialias: true)
      end
      inst.erase!
      r[:img] = true
    end
    r
  end

  # Place a definition by the base-centre of its bounding box.
  #   rot: degrees about Z; s: [sx, sy, sz] applied before rotation (use -1 to mirror).
  def self.place(defn, cx, cy, z, rot = 0, s = [1, 1, 1], name = nil, ents = container("Mobiliario"))
    b = defn.bounds
    tc = Geom::Transformation.translation(ORIGIN - Geom::Point3d.new(b.center.x, b.center.y, b.min.z))
    t = Geom::Transformation.translation(pt(cx, cy, z) - ORIGIN) *
        Geom::Transformation.rotation(ORIGIN, Z_AXIS, rot.degrees) *
        Geom::Transformation.scaling(*s) * tc
    i = ents.add_instance(defn, t)
    i.name = name || defn.name.sub("WH ", "")
    i
  end

  # Place a definition by its own origin (a tap whose origin is its base centre).
  #   rot: degrees about Z; s: one uniform scale or [sx, sy, sz].
  def self.place_origin(defn, x, y, z, rot = 0, s = 1, name = nil, ents = container("Mobiliario"))
    s = [s, s, s] unless s.is_a?(Array)
    t = Geom::Transformation.translation(pt(x, y, z) - ORIGIN) *
        Geom::Transformation.rotation(ORIGIN, Z_AXIS, rot.degrees) *
        Geom::Transformation.scaling(*s)
    i = ents.add_instance(defn, t)
    i.name = name || defn.name.sub("WH ", "")
    i
  end

  # Place a definition by anchoring its rotated, scaled bounds, one anchor per world axis:
  #   [:min, v]  that side of the bounds sits at v (a back against a wall face, a base on a floor)
  #   [:max, v]  the far side sits at v (a top under a ceiling, a back against an east or north wall)
  #   [:mid, v]  the bounds are centred on v
  # rot: degrees about Z; s: one uniform scale or [sx, sy, sz] (use -1 to mirror), applied before
  # the rotation. Returns the instance.
  def self.place_fit(defn, x, y, z, rot = 0, s = 1, name = nil, ents = container("Mobiliario"))
    s = [s, s, s] unless s.is_a?(Array)
    i = place(defn, 0, 0, 0, rot, s, name, ents)
    b = i.bounds
    d = [x, y, z].each_with_index.map do |(how, v), ax|
      at = { min: b.min.to_a[ax], max: b.max.to_a[ax], mid: b.center.to_a[ax] }.fetch(how)
      v.mm - at
    end
    i.transform!(Geom::Transformation.translation(Geom::Vector3d.new(*d)))
    i
  end

  # Lengthen (or, with a negative +extra+, shorten) the cords or rod of a hanging fitting inside
  # its definition, so it reaches the ceiling at the scale it is placed at. Everything above the
  # horizontal plane z = z_cut rises by +extra+; whatever crosses the plane is stretched:
  #   child groups / instances wholly above the plane  -> moved up (ceiling cups, canopy)
  #   child groups / instances crossing the plane      -> scaled in z about their own bottom so the
  #                                                       top rises by extra (cords, feed cable)
  #   loose edges and faces wholly above the plane     -> moved up (the top ring of a rod drawn as
  #                                                       loose geometry; its side faces follow)
  # z_cut and extra are mm in the definition's own axes (divide world mm by the placing scale).
  # Pick z_cut where only straight vertical cords or rods cross it. Returns [moved, stretched, loose entities moved].
  def self.stretch_z(defn, z_cut, extra)
    ents = defn.entities
    zc = z_cut.mm; dz = extra.mm
    moved = stretched = 0
    ents.select { |e| e.respond_to?(:definition) }.each do |e|
      b = e.bounds
      if b.min.z >= zc
        e.transform!(Geom::Transformation.translation(Geom::Vector3d.new(0, 0, dz))); moved += 1
      elsif b.max.z > zc
        h = b.max.z - b.min.z
        e.transform!(Geom::Transformation.scaling(Geom::Point3d.new(b.center.x, b.center.y, b.min.z), 1, 1, (h + dz) / h)); stretched += 1
      end
    end
    # Loose geometry is moved as whole edges and faces: moving the bare vertices of a thin rod
    # (transform_by_vectors, or transform_entities with vertices) left the rod where it was and
    # split neighbouring faces in the pipe pendant.
    loose = ents.grep(Sketchup::Edge).select { |e| e.start.position.z > zc && e.end.position.z > zc } +
            ents.grep(Sketchup::Face).select { |f| f.vertices.all? { |v| v.position.z > zc } }
    ents.transform_entities(Geom::Transformation.translation(Geom::Vector3d.new(0, 0, dz)), loose) unless loose.empty?
    defn.invalidate_bounds
    [moved, stretched, loose.size]
  end

  # Summary of what a definition holds, for deciding how to handle a sourced file: its direct
  # children (class, name or definition name, hidden, bounds in the definition's axes, mm) and
  # the loose faces and edges, largest first. Keep +limit+ small: results go through eval_ruby.
  def self.contents(defn, limit = 12)
    rows = defn.entities.select { |e| e.respond_to?(:definition) }.map do |e|
      b = e.bounds
      [e.is_a?(Sketchup::Group) ? "G" : "C", e.name.empty? ? e.definition.name : e.name, e.hidden? || !e.layer.visible?,
       b.min.to_a.map { |v| v.to_mm.round }, b.max.to_a.map { |v| v.to_mm.round }]
    end
    { children: rows.size, faces: defn.entities.grep(Sketchup::Face).size, edges: defn.entities.grep(Sketchup::Edge).size,
      list: rows.sort_by { |r| -r[4][2] }.first(limit) }
  end

  # ---- looking -----------------------------------------------------------
  # Point the view for a check screenshot. eye and target in mm. Perspective with +fov+ degrees,
  # or a parallel view +height+ mm tall when height is given. A camera looking straight down (or
  # up) gets north at the top of the image.
  def self.cam(eye, target, fov: 60, height: nil)
    e = pt(*eye); t = pt(*target)
    up = (t - e).parallel?(Z_AXIS) ? Y_AXIS : Z_AXIS
    c = Sketchup::Camera.new(e, t, up)
    if height
      c.perspective = false; c.height = height.mm
    else
      c.perspective = true; c.fov = fov
    end
    model.active_view.camera = c
    true
  end

  # Temporary horizontal section cut for looking into a storey: keeps what is below z (mm).
  # HM.cut(nil) removes it again. It is one top-level entity named "HM corte temporal": always remove
  # it before saving, or the floor-plan scenes and the entity count change.
  def self.cut(z)
    model.entities.grep(Sketchup::SectionPlane).select { |s| s.name == "HM corte temporal" }.each(&:erase!)
    return nil unless z
    sp = model.entities.add_section_plane([0, 0, z.mm], [0, 0, -1])
    sp.name = "HM corte temporal"
    sp.activate
    model.rendering_options["DisplaySectionPlanes"] = false
    z
  end

  # World-space bounds of an instance/group in mm: {min: [...], max: [...]}.
  def self.bbox_mm(e)
    b = e.bounds
    { min: b.min.to_a.map { |v| v.to_mm.round }, max: b.max.to_a.map { |v| v.to_mm.round } }
  end

  # What is below a point: cast a ray straight down from x, y, z_from (mm) and return
  # [hit z mm, top-level container name, innermost entity name] of the first face hit, or nil.
  # The top-level containers named in +skip+ (e.g. "Mobiliario" when grounding an item) and the
  # entities in +ignore+ are hidden for the cast and shown again after, so a support whose top is
  # coplanar with the item's base (a tank on its plinth, a wheel on a pad) is still found; stepping
  # past a skipped hit instead jumped through that shared plane. Hidden geometry is not hit.
  # For grounding checks (docs/gotchas.md: ground every item on what is actually below it).
  def self.support_z(x, y, z_from, skip: [], ignore: [])
    hide = model.entities.grep(Sketchup::Group).select { |g| skip.include?(g.name) && !g.hidden? } +
           ignore.reject(&:hidden?)
    hide.each { |e| e.hidden = true }
    hit = model.raytest([pt(x, y, z_from), Geom::Vector3d.new(0, 0, -1)], true)
    return nil unless hit
    top = hit[1].first
    inner = hit[1].reverse.find { |e| e.respond_to?(:name) && !e.name.empty? }
    [hit[0].z.to_mm.round(1), top.respond_to?(:name) ? top.name : "", inner ? inner.name : ""]
  ensure
    hide.each { |e| e.hidden = false } if hide
  end

  # ---- presenting --------------------------------------------------------
  # Group +name+ inside top-level container +cname+ with its own tag +tagname+. Used for
  # per-storey annotation: the container tag (Textos, Acotaciones) is the master switch for
  # exterior scenes, the sub tag picks the storey in each floor plan.
  def self.subgroup(cname, name, tagname = name)
    ents = container(cname)
    g = ents.grep(Sketchup::Group).find { |e| e.name == name }
    unless g
      g = ents.add_group
      g.name = name
      g.layer = tag(tagname)
    end
    g.entities
  end

  # Room name plus an optional area line +gap+ south of it (docs/gotchas.md: size to fit).
  # +area+ is a number (printed "12.34 m²") or the exact text of the line.
  def self.room_label(name, x, y, h, z, area: nil, into: nil, area_h: 130, gap: 250)
    g = label(name, x, y, h, z, into: into)
    g.name = name
    if area
      txt = area.is_a?(String) ? area : format("%.2f m²", area)
      a = label(txt, x, y - gap, area_h, z, into: into)
      a.name = "#{name} area"
    end
    g
  end

  # Chain of linear dimensions between consecutive +stations+ (mm) along +axis+ (:x or :y).
  # The measured points lie on the line other-coordinate = +at+, at height z; the dimension
  # line is drawn +off+ mm from it (sign gives the side). Returns the number of dimensions.
  # aligned: text runs along the dimension line, above it (screen-horizontal text on vertical
  # chains is ~700 mm wide at plan scale and collides with neighbouring chains).
  # Set model.options["UnitsOptions"]["SuppressUnitsDisplay"] = true to drop the "mm" suffix.
  def self.dim_chain(ents, axis, stations, at, off, z = 0, aligned: true)
    v = axis == :x ? Geom::Vector3d.new(0, off.mm, 0) : Geom::Vector3d.new(off.mm, 0, 0)
    stations.each_cons(2).map do |a, b|
      p0, p1 = axis == :x ? [pt(a, at, z), pt(b, at, z)] : [pt(at, a, z), pt(at, b, z)]
      d = ents.add_dimension_linear(p0, p1, v)
      if aligned
        d.has_aligned_text = true
        d.aligned_text_position = Sketchup::DimensionLinear::ALIGNED_TEXT_ABOVE
      end
      d
    end.size
  end

  # Persistent, named horizontal section plane keeping what is below z (floor plans). Unlike
  # HM.cut it stays in the model; scenes store which plane is active.
  def self.plan_plane(name, z)
    sp = model.entities.grep(Sketchup::SectionPlane).find { |s| s.name == name }
    unless sp
      sp = model.entities.add_section_plane([0, 0, z.mm], [0, 0, -1])
      sp.name = name
    end
    sp.set_plane([pt(0, 0, z), Geom::Vector3d.new(0, 0, -1)])
    sp
  end

  # Site geolocation for shadows. tz in hours (UTC-6 => -6). Ground-plane shadows off: the
  # ground is real geometry (docs/gotchas.md).
  def self.sun(lat, lon, tz, city: nil, country: nil)
    si = model.shadow_info
    si["City"] = city if city
    si["Country"] = country if country
    si["Latitude"] = lat; si["Longitude"] = lon; si["TZOffset"] = tz
    si["DaylightSavings"] = false
    si["DisplayOnGroundPlane"] = false
    si["SunDirection"].to_a.map { |c| c.round(3) }
  end

  # Shadow time is read as local model time: pass the LOCAL clock through Time.utc.
  def self.local_time(y, mo, d, h, mi = 0); Time.utc(y, mo, d, h, mi); end

  # The style made by HM.style_variant for +tag+ (exact "<tag>:" description prefix).
  def self.style(tag)
    model.styles.find { |s| s.description.to_s.start_with?("#{tag}:") } or raise "no style #{tag}"
  end

  def self.slug(s); s.unicode_normalize(:nfd).gsub(/\p{Mn}/, "").downcase.gsub(/[^a-z0-9]+/, "-").gsub(/\A-|-\z/, ""); end

  # Create or update scene +name+ and store everything on the page itself (docs/gotchas.md):
  # camera (perspective +fov+, or parallel +height+ mm), tag visibility (+hide+ lists hidden tag
  # names, every other tag shown), the active section plane (+cut+, a SectionPlane or nil),
  # and shadows (+time+ from HM.local_time, or nil for shadows off). The page uses the style
  # given as +style+ (a Sketchup::Style, e.g. from HM.style_variant), else the selected one.
  # Per-page rendering options do not persist while a page uses a style (SketchUp reads
  # the style back; seen in 2022), so any rendering difference between scenes needs its own style.
  # +sun+ overrides shadow_info keys (Light, Dark). +index+ places a new page in the scene list.
  # +fog+: nil leaves fog alone; false turns it off; [start_m, end_m] turns it on in the
  # background colour. Fog is a page property (seen in 2022), not a style one (selecting a style
  # does not change DisplayFog), so it is stored on the page. Fog also stops the sky being drawn:
  # the background colour fills the sky, so a fogged style needs a sky-coloured background.
  # Returns the page.
  def self.scene(name, eye, target, fov: 35, height: nil, hide: [], cut: nil, time: nil, style: nil, sun: {}, index: nil, fog: nil)
    hide = hide + ["Terminados"] if name =~ PLAN_SCENE && !hide.include?("Terminados")
    pages = model.pages
    model.styles.selected_style = style if style
    model.layers.each { |l| l.visible = !hide.include?(l.name) unless l == model.layers[0] }
    model.entities.active_section_plane = cut
    si = model.shadow_info
    si["DisplayShadows"] = !time.nil?
    si["ShadowTime"] = time if time
    si["DisplayOnGroundPlane"] = false
    cam(eye, target, fov: fov, height: height)
    page = pages[name]
    if page
      pages.selected_page = page
      model.styles.selected_style = style if style
      model.layers.each { |l| l.visible = !hide.include?(l.name) unless l == model.layers[0] }
      model.entities.active_section_plane = cut
      cam(eye, target, fov: fov, height: height)
      page.update
    else
      page = index ? pages.add(name, PAGE_USE_ALL, index) : pages.add(name)
    end
    e = pt(*eye); t = pt(*target)
    up = (t - e).parallel?(Z_AXIS) ? Y_AXIS : Z_AXIS
    page.camera.set(e, t, up)
    if height
      page.camera.perspective = false; page.camera.height = height.mm
    else
      page.camera.perspective = true; page.camera.fov = fov
    end
    model.layers.each { |l| page.set_visibility(l, !hide.include?(l.name)) unless l == model.layers[0] }
    page.shadow_info["DisplayShadows"] = !time.nil?
    page.shadow_info["ShadowTime"] = time if time
    page.shadow_info["DisplayOnGroundPlane"] = false
    sun.each { |k, v| page.shadow_info[k] = v }
    unless fog.nil?
      ro = page.rendering_options
      ro["DisplayFog"] = !!fog
      if fog
        ro["FogUseBkColor"] = true
        ro["FogStartDist"] = fog[0].m
        ro["FogEndDist"] = fog[1].m
      end
    end
    page
  end

  # A second style that copies every rendering option of +base+ (a Sketchup::Style) and then
  # applies +overrides+. The model can only gain a style from a .style file, so it loads
  # +file+ (a stock SketchUp style) as the vessel; a style already carrying +tag+ in its
  # description is reused. Leaves +base+ selected. Returns the new style.
  def self.style_variant(base, tag, overrides, file = "C:/ProgramData/SketchUp/SketchUp 2024/SketchUp/Styles/Default Styles/04Shaded with textures.style")
    # Match "<tag>:" at the start: "Proyecto Marzo" is a substring of "Proyecto Marzo plano".
    st = model.styles.find { |s| s.description.to_s.start_with?("#{tag}:") }
    unless st
      before = model.styles.to_a
      model.styles.add_style(file, false)
      st = (model.styles.to_a - before).first or raise "style not added from #{file}"
    end
    model.styles.selected_style = base
    ro = model.rendering_options
    keep = ro.keys.map { |k| [k, ro[k]] }
    model.styles.selected_style = st
    keep.each { |k, v| (ro[k] = v) rescue nil }
    overrides.each { |k, v| ro[k] = v }
    model.styles.update_selected_style
    st.description = "#{tag}: #{base.name} with #{overrides.map { |k, v| "#{k}=#{v.is_a?(Sketchup::Color) ? v.to_a[0, 3].join(',') : v}" }.join(', ')}"
    model.styles.selected_style = base
    st
  end

  # Export one stored scene to <project>/renders/<scene-slug>.png. One call per scene; re-run
  # after furniture changes. Returns the path.
  def self.export_scene(name, w: 2400, h: 1350, dir: nil)
    page = model.pages[name] or raise "no scene named #{name}"
    dir ||= File.join(File.dirname(File.dirname(model.path)), "renders")
    Dir.mkdir(dir) unless File.directory?(dir)
    model.pages.selected_page = page
    view = model.active_view
    view.refresh
    path = File.join(dir, "#{slug(name)}.png")
    view.write_image(filename: path, width: w, height: h, antialias: true, transparent: false) or
      raise "write_image failed for #{name}"
    path
  end

  # Exporta las escenas de planos (PLAN_SCENE) a +dir+, una por temporizador, para que la llamada MCP no se
  # bloquee. Al terminar regresa a la escena +back+ y escribe <dir>/_export.json con {escena: [x0,y0,x1,y1]},
  # la proyección de +box+ ([x0,y0,z0,x1,y1,z1] mm) escalada por la altura a w x h, o solo {} sin box. +box+
  # también puede ser un Hash {clave: caja}, y entonces cada escena guarda {clave: rectángulo}. Devuelve
  # el número de escenas; el avance queda en HM.export_estado.
  def self.export_estado; @export_estado; end
  def self.export_plans(dir, box: nil, back: nil, w: 2400, h: 1350)
    require "json"
    require "fileutils"
    FileUtils.mkdir_p(dir)
    names = model.pages.map(&:name).select { |n| n =~ PLAN_SCENE }
    back ||= model.pages.selected_page&.name
    proj = {}
    @export_estado = "0/#{names.size}"
    paso = lambda do |i|
      UI.start_timer(0.05, false) do
        begin
          if i < names.size
            export_scene(names[i], w: w, h: h, dir: dir)
            if box
              v = model.active_view
              s = h.to_f / v.vpheight
              rect = lambda do |bx|
                pts = [0, 3].product([1, 4], [2, 5]).map { |a, b, c| v.screen_coords(pt(bx[a], bx[b], bx[c])) }
                xs = pts.map { |q| (q.x - v.vpwidth / 2.0) * s + w / 2.0 }
                ys = pts.map { |q| q.y * s }
                [xs.min, ys.min, xs.max, ys.max].map { |c| c.round(1) }
              end
              # Una caja da un rectángulo; una lista de cajas, un hash {clave: rectángulo} si box es Hash.
              proj[slug(names[i])] = box.is_a?(Hash) ? box.transform_values(&rect) : rect.(box)
            end
            @export_estado = "#{i + 1}/#{names.size}"
            paso.(i + 1)
          else
            model.pages.selected_page = model.pages[back] if back && model.pages[back]
            File.write(File.join(dir, "_export.json"), JSON.generate(proj))
            @export_estado = "listo"
          end
        rescue => e
          @export_estado = "ERR #{e.class}: #{e.message}"
        end
      end
    end
    paso.(0)
    names.size
  end

  # ---- terminados (fase R3m de un proyecto residencial) ---------------------
  # Escenas de planos: con la etiqueta "Terminados" oculta. Todas las demás la muestran.
  PLAN_SCENE = /\A(LA |LI |Planta|Fachada)/.freeze

  # Avisos de texmat: eval_ruby no captura stdout, así que quedan aquí para consultarlos.
  def self.avisos; @avisos ||= []; end

  # Material con una textura de w_mm x h_mm reales. Si falta el archivo, solo el color y un aviso.
  # Repetible: si ya trae ese archivo a ese tamaño no se toca (reasignarla cambiaría el color).
  def self.texmat(name, file, w_mm, h_mm, rgb)
    mt = model.materials[name] || model.materials.add(name)
    unless file && File.file?(file)
      avisos << "texmat #{name}: no existe #{file.inspect}, queda solo el color"
      mt.color = Sketchup::Color.new(*rgb) unless mt.texture
      return mt
    end
    tx = mt.texture
    same = tx && File.basename(tx.filename.to_s.tr("\\", "/")) == File.basename(file) &&
           (tx.width.to_mm - w_mm).abs < 0.5 && (tx.height.to_mm - h_mm).abs < 0.5
    unless same
      mt.color = Sketchup::Color.new(*rgb)
      mt.texture = file
      mt.texture.size = [w_mm.mm, h_mm.mm]
    end
    mt
  end

  # Materiales "Tm" del cuadro de Materiales R3m: [nombre, mosaico U mm, mosaico V mm, respaldo RGB].
  # Sin mosaico (U nil): color liso. La clave del archivo es el nombre en minúsculas con "_".
  TM_TABLE = [
    ["Tm Duela encino", 1800, 720, [196, 160, 112]], ["Tm Encino chapa", 1830, 1830, [196, 160, 112]],
    ["Tm Porcelanato piso", 2400, 1200, [222, 216, 204]], ["Tm Azulejo humedo", 1200, 1200, [176, 170, 160]],
    ["Tm Basalto despiece", 1200, 600, [84, 84, 86]], ["Tm Travertino despiece", 2400, 1200, [224, 214, 196]],
    ["Tm Adoquin", 2000, 2000, [96, 96, 98]], ["Tm Cuarzo cubierta", 1200, 1200, [238, 238, 234]],
    ["Tm Chapa nogal", 1800, 1800, [95, 62, 40]],
    ["Tm Acero negro", nil, nil, [35, 36, 38]], ["Tm Placa blanca", nil, nil, [248, 248, 246]],
    ["Tm Led", nil, nil, [250, 230, 190]], ["Tm Lino cortina", nil, nil, [214, 206, 190]],
    ["Tm Tela oliva", nil, nil, [107, 112, 82]], ["Tm Tela terracota", nil, nil, [176, 104, 74]],
    ["Tm Tela arena", nil, nil, [206, 196, 176]]
  ].freeze

  # Crea o completa todos los "Tm". Repetible. Devuelve [cuántos hay, avisos de archivos faltantes].
  def self.tm_materials(dir = File.join(File.dirname(File.dirname(model.path)), "texturas"))
    before = avisos.size
    TM_TABLE.each do |name, w, h, rgb|
      if w
        texmat(name, File.join(dir, "#{name.downcase.tr(' ', '_')}_sk.jpg"), w, h, rgb)
      else
        mat(name, rgb)
      end
    end
    [TM_TABLE.count { |n, *| model.materials[n] }, avisos[before..-1]]
  end

  # Purga de cierre de fase: materials.purge_unused también quitaría los "Tm" que esa fase aún no usa
  # (basalto hasta T5), y V4 los pide todos. Por eso se reponen después de purgar. También HM.setup,
  # porque la purga borra sus materiales sin uso y @m se queda con referencias muertas.
  def self.r3m_purge
    model.definitions.purge_unused
    model.materials.purge_unused
    setup
    tm_materials
  end

  # Caja como HM.box, con tope de astilla de 0.9 (2651.06 - 2650.06 da 0.99999 y HM.box devolvería nil en
  # silencio): aquí falla si no se crea. Todas sus caras en +mt+, y en la cara +face+ (:top :n :s :e :w)
  # la textura colocada con origen exacto: el despiece no depende de dónde caiga el origen del modelo.
  #   origin: [x, y] en :top; [a, z] en una cara vertical, con a a lo largo del muro (x en :n/:s, y en :e/:w)
  #   rot: 0  -> U hacia +a (o +x), V hacia +z (o +y)
  #        90 -> U hacia +z (o +y), V hacia -a (o -x)
  def self.finish(ents, x0, y0, z0, x1, y1, z1, mt, face: nil, origin: nil, rot: 0, name: nil)
    x0, x1 = [x0, x1].minmax; y0, y1 = [y0, y1].minmax; z0, z1 = [z0, z1].minmax
    raise "HM.finish #{name}: astilla #{[x1 - x0, y1 - y0, z1 - z0].inspect}" if x1 - x0 < 0.9 || y1 - y0 < 0.9 || z1 - z0 < 0.9
    raise "HM.finish #{name}: rot #{rot} (usa 0 o 90)" unless [0, 90].include?(rot)
    g = ents.add_group
    f = g.entities.add_face(pt(x0, y0, z0), pt(x1, y0, z0), pt(x1, y1, z0), pt(x0, y1, z0))
    raise "HM.finish #{name}: sin cara" unless f
    f.reverse! if f.normal.z < 0
    f.pushpull((z1 - z0).mm)
    fs = g.entities.grep(Sketchup::Face)
    raise "HM.finish #{name}: #{fs.size} caras en lugar de 6" unless fs.size == 6
    fs.each { |q| q.material = mt }
    g.name = name if name
    g.set_attribute("hm", "box", false)   # Terminados no entra en clean_seams ni clean_plates
    return g unless face && mt.texture
    w = mt.texture.width.to_mm; h = mt.texture.height.to_mm
    du, dv = rot == 0 ? [[w, 0], [0, h]] : [[0, w], [-h, 0]]
    at, nrm = case face
              when :top then [lambda { |a, b| pt(a, b, z1) }, [0, 0, 1]]
              when :n   then [lambda { |a, b| pt(a, y1, b) }, [0, 1, 0]]
              when :s   then [lambda { |a, b| pt(a, y0, b) }, [0, -1, 0]]
              when :e   then [lambda { |a, b| pt(x1, a, b) }, [1, 0, 0]]
              when :w   then [lambda { |a, b| pt(x0, a, b) }, [-1, 0, 0]]
              else raise "HM.finish #{name}: cara #{face.inspect}"
              end
    tf = fs.find { |q| q.normal.to_a.zip(nrm).all? { |c, d| (c - d).abs < 0.001 } } or raise "HM.finish #{name}: no hallé #{face}"
    oa, ob = origin || (case face when :top then [x0, y0] when :n, :s then [x0, z0] else [y0, z0] end)
    tf.position_material(mt, [at.(oa, ob), [0, 0], at.(oa + du[0], ob + du[1]), [1, 0], at.(oa + dv[0], ob + dv[1]), [0, 1]], true)
    g
  end

  # Texto 3D parado sobre una cara sur (mira a -y) y centrado en la caja x0->x1, z0->z1: el dorso queda
  # en y_back y el grueso sale hacia -y. Todas sus caras en +mt+. Devuelve el grupo; se lee de oeste a este.
  def self.wall_text(ents, str, x0, x1, y_back, z0, z1, thick, mt, font: "Arial", bold: true, height: nil, name: nil)
    g = ents.add_group
    g.entities.add_3d_text(str, TextAlignLeft, font, bold, false, (height || z1 - z0).mm, 0.0, 0.0, true, thick.mm)
    raise "HM.wall_text #{name}: sin geometría" if g.entities.grep(Sketchup::Face).empty?
    g.entities.grep(Sketchup::Face).each { |f| f.material = mt }
    g.name = name if name
    g.set_attribute("hm", "box", false)
    g.transform!(Geom::Transformation.rotation(ORIGIN, X_AXIS, 90.degrees))
    b = g.bounds
    tx = ((x0 + x1) / 2.0).mm - b.center.x; ty = y_back.mm - b.max.y; tz = ((z0 + z1) / 2.0).mm - b.center.z
    g.transform!(Geom::Transformation.translation(Geom::Vector3d.new(tx, ty, tz)))
    g
  end

  # Cortina plisada: prisma cerrado de banda en zigzag, de a0 a a1 a lo largo de +axis+ (:x, :y) y
  # exactamente de b - amp a b + amp en el otro eje. Cada pliegue (+pitch+) son 2 caras por lado.
  # Banda y no diente con espalda plana: el paño se ve desde dentro y desde fuera, y HM.drape no sabe cuál.
  def self.drape(ents, axis, a0, a1, b, z0, z1, mt, pitch: 120, amp: 30, name: nil)
    a0, a1 = [a0, a1].minmax
    n = [((a1 - a0) / pitch.to_f).round, 1].max
    th = [amp * 0.4, 6.0].min
    st = (a1 - a0) / (2.0 * n)
    idx = (0..2 * n).to_a
    front = idx.map { |i| [a0 + st * i, i.odd? ? b + amp : b - amp + th] }
    back  = idx.reverse.map { |i| [a0 + st * i, i.odd? ? b + amp - th : b - amp] }
    pts = (front + back).map { |a, c| axis == :x ? [a, c] : [c, a] }
    g = prism(ents, pts, z0, z1, mt, name)
    g.entities.grep(Sketchup::Edge).each do |e|
      next unless e.line[1].parallel?(Z_AXIS)
      next if e.faces.any? { |f| (f.bounds.width.to_mm < th + 0.01 && axis == :x) || (f.bounds.height.to_mm < th + 0.01 && axis == :y) }
      e.soft = true; e.smooth = true
    end
    g
  end

  # Definición de manija de palanca (T2 de R3m), una sola para todas las instancias. Origen en la cara de
  # la hoja, al centro de la roseta; +X sale de la hoja; +Y es hacia donde apunta la palanca. Repetible.
  def self.lever_def(mt, name: "Manija", rosette: [50, 3], neck: [16, 45], lever: [16, 120])
    d = model.definitions[name]
    return d if d
    d = model.definitions.add(name)
    tube(d.entities, [[0, 0, 0], [rosette[1], 0, 0]], rosette[0], mt, "Roseta", 24)
    tube(d.entities, [[rosette[1], 0, 0], [rosette[1] + neck[1], 0, 0]], neck[0], mt, "Cuello")
    xl = rosette[1] + neck[1] - lever[0] / 2.0   # la palanca remata a ras con el extremo del cuello
    tube(d.entities, [[xl, 0, 0], [xl, lever[1], 0]], lever[0], mt, "Palanca")
    d
  end

  # Instancia de +defn+ (HM.lever_def) en x,y,z: +normal+ sale de la hoja y +dir+ es hacia la bisagra, ambos
  # unitarios sobre los ejes. Sin espejo: si normal x dir apunta hacia abajo, la pieza gira sobre su palanca,
  # y como es simétrica respecto a ese eje queda igual.
  def self.lever_at(ents, defn, x, y, z, normal, dir, name)
    n = Geom::Vector3d.new(*normal); h = Geom::Vector3d.new(*dir)
    i = ents.add_instance(defn, Geom::Transformation.axes(pt(x, y, z), n, h, n * h))
    i.name = name
    i
  end

  # Sustituye el componente de una instancia sin borrarla: el nombre, el persistent_id y lo oculto por
  # escena se quedan (LA y LI ocultan por persistent_id). Escala uniforme, la mayor que cabe en +box+;
  # centra la definición girada +rot+ grados sobre Z en box y apoya su base en box z0.
  #   box: [x0, y0, z0, x1, y1, z1] en mm, en los ejes del padre de la instancia.
  # Devuelve {min:, max:, scale:} en mm, para comparar con la huella del cuadro.
  def self.swap(inst, defn, box:, rot: 0)
    x0, y0, z0, x1, y1, z1 = box
    x0, x1 = [x0, x1].minmax; y0, y1 = [y0, y1].minmax; z0, z1 = [z0, z1].minmax
    r = Geom::Transformation.rotation(ORIGIN, Z_AXIS, rot.degrees)
    bb = Geom::BoundingBox.new
    (0..7).each { |i| bb.add(defn.bounds.corner(i).transform(r)) }
    raise "HM.swap #{defn.name}: definición sin volumen" if [bb.width, bb.height, bb.depth].min <= 0
    s = [(x1 - x0).mm / bb.width, (y1 - y0).mm / bb.height, (z1 - z0).mm / bb.depth].min
    t = Geom::Transformation.translation(pt((x0 + x1) / 2.0, (y0 + y1) / 2.0, z0) - ORIGIN) *
        Geom::Transformation.scaling(ORIGIN, s) *
        Geom::Transformation.translation(ORIGIN - Geom::Point3d.new(bb.center.x, bb.center.y, bb.min.z)) * r
    inst.definition = defn
    inst.transformation = t
    bbox_mm(inst).merge(scale: s.round(4))
  end

  # Caja para HM.swap o HM.place_fit a partir de la escala y de un anclaje por eje: x:, y:, z: son
  # [:min | :max | :c, valor en mm], la cara o el centro de la pieza ya girada y a escala.
  # +rt+ es la Transformation del giro (sin escala). Devuelve [x0,y0,z0,x1,y1,z1].
  def self.anchor_box(defn, rt, s, x:, y:, z:)
    bb = Geom::BoundingBox.new
    (0..7).each { |i| bb.add(defn.bounds.corner(i).transform(rt)) }
    dims = [bb.width, bb.height, bb.depth].map { |v| v.to_f.to_mm * s }
    pares = [x, y, z].each_with_index.map do |(modo, v), i|
      case modo
      when :min then [v, v + dims[i]]
      when :max then [v - dims[i], v]
      when :c   then [v - dims[i] / 2.0, v + dims[i] / 2.0]
      else raise "anchor_box: modo #{modo.inspect}"
      end
    end
    [pares[0][0], pares[1][0], pares[2][0], pares[0][1], pares[1][1], pares[2][1]]
  end

  def self.rot_z(deg)
    Geom::Transformation.rotation(ORIGIN, Z_AXIS, deg.degrees)
  end

  # Instancia nueva de +defn+ en +ents+ con giro libre (x_axis, y_axis, z_axis: a dónde va cada eje del
  # archivo), escala +s+ y anclaje como anchor_box. Para lo que HM.swap no puede: guitarras de pie.
  def self.place_fit(ents, defn, axes:, s:, x:, y:, z:, name: nil)
    rt = Geom::Transformation.axes(ORIGIN, *axes.map { |a| Geom::Vector3d.new(*a) })
    b = anchor_box(defn, rt, s, x: x, y: y, z: z)
    bb = Geom::BoundingBox.new
    (0..7).each { |i| bb.add(defn.bounds.corner(i).transform(rt)) }
    t = Geom::Transformation.translation(pt((b[0] + b[3]) / 2.0, (b[1] + b[4]) / 2.0, b[2]) - ORIGIN) *
        Geom::Transformation.scaling(ORIGIN, s) *
        Geom::Transformation.translation(ORIGIN - Geom::Point3d.new(bb.center.x, bb.center.y, bb.min.z)) * rt
    inst = ents.add_instance(defn, t)
    inst.name = name if name
    inst
  end

  # Fase de componentes: sustituye la caja +g+ (un grupo de la fase de cajas) por una instancia de +defn+ en el
  # mismo padre, girada +rot+ grados en Z (o con +axes+, como place_fit: a dónde va cada eje del archivo), a escala
  # uniforme +s+ (por omisión la mayor que cabe) y anclada por eje en la caja: x:, y:, z: = :min | :max | :c.
  # +box+ ([x0,y0,z0,x1,y1,z1] mm, ejes del padre) reemplaza los límites de +g+ como envolvente. La transformación
  # completa se calcula antes de add_instance (docs/gotchas.md). Con keep: true la caja no se borra.
  # Devuelve {min:, max:, s:, smax:} en mm; s > smax quiere decir que la pieza no cabe en la envolvente.
  def self.box_swap(g, defn, rot: 0, axes: nil, s: nil, x: :c, y: :c, z: :min, box: nil, name: nil, keep: false)
    b = g.bounds
    bx = box || [b.min.x, b.min.y, b.min.z, b.max.x, b.max.y, b.max.z].map(&:to_mm)
    rt = axes ? Geom::Transformation.axes(ORIGIN, *axes.map { |a| Geom::Vector3d.new(*a) }) : rot_z(rot)
    bb = Geom::BoundingBox.new
    (0..7).each { |i| bb.add(defn.bounds.corner(i).transform(rt)) }
    dims = [bb.width, bb.height, bb.depth].map(&:to_mm)
    smax = (0..2).map { |i| (bx[i + 3] - bx[i]) / dims[i] }.min
    s ||= smax
    anc = [x, y, z].each_with_index.map do |mode, i|
      v = { min: bx[i], max: bx[i + 3], c: (bx[i] + bx[i + 3]) / 2.0 }.fetch(mode)
      [mode, v]
    end
    ab = anchor_box(defn, rt, s, x: anc[0], y: anc[1], z: anc[2])
    t = Geom::Transformation.translation(pt((ab[0] + ab[3]) / 2.0, (ab[1] + ab[4]) / 2.0, ab[2]) - ORIGIN) *
        Geom::Transformation.scaling(ORIGIN, s) *
        Geom::Transformation.translation(ORIGIN - Geom::Point3d.new(bb.center.x, bb.center.y, bb.min.z)) * rt
    inst = g.parent.entities.add_instance(defn, t)
    inst.name = name || g.name
    g.erase! unless keep
    bbox_mm(inst).merge(s: s.round(4), smax: smax.round(4))
  end

  # Todo lo de una definición de Warehouse a Layer0, recorriendo sus anidadas. Devuelve las entidades movidas.
  def self.layer0_def(defn, visto = {})
    return 0 if visto[defn]
    visto[defn] = true
    l0 = model.layers[0]
    n = 0
    defn.entities.each do |e|
      next unless e.respond_to?(:layer)
      if e.layer != l0
        e.layer = l0
        n += 1
      end
      n += layer0_def(e.definition, visto) if e.respond_to?(:definition)
    end
    n
  end

  # Placas contiguas de Terminados, que no entra en clean_seams: las caras de extremo (normal +-x) que tocan
  # a otra placa de +groups+ pasan a BURIED. Si solo parte de la cara toca, se parte con una arista oculta
  # en cada límite del contacto, para que el tramo libre (la jamba de un vano) conserve su material. Sigue
  # siendo sólido cerrado. Solo para grupos sin giro, con su z y su y en los ejes del padre. Devuelve
  # el número de caras enterradas.
  def self.bury_abutting(groups)
    bur = mat(BURIED, [128, 128, 128], 0.0)
    eps = 0.01
    lim = lambda { |g| b = g.bounds; (b.min.to_a + b.max.to_a).map { |v| v.to_f.to_mm } }
    cajas = groups.map { |g| [g, lim.(g)] }
    n = 0
    cajas.each do |g, a|
      [[0, -1.0], [3, 1.0]].each do |i, sg|
        x = a[i]
        tramos = cajas.reject { |h, _| h == g }.map do |_, b|
          next unless (b[3 - i] - x).abs < eps                      # su extremo opuesto en el mismo x
          next unless [a[1], b[1]].max < [a[4], b[4]].min - eps      # misma franja en y
          z0 = [a[2], b[2]].max; z1 = [a[5], b[5]].min
          z1 > z0 + eps ? [z0, z1] : nil
        end.compact
        next if tramos.empty?
        cortes = tramos.flatten.uniq.select { |z| z > a[2] + eps && z < a[5] - eps }
        cortes.each do |z|
          e = g.entities.add_line(pt(x, a[1], z), pt(x, a[4], z)) or raise "bury_abutting #{g.name}: sin arista en z #{z}"
          e.hidden = true
        end
        g.entities.grep(Sketchup::Face).each do |f|
          next unless f.normal.x * sg > 0.9999
          fb = f.bounds; zc = (fb.min.z.to_f.to_mm + fb.max.z.to_f.to_mm) / 2
          next unless tramos.any? { |z0, z1| zc > z0 && zc < z1 }
          f.material = bur
          f.back_material = bur
          n += 1
        end
      end
    end
    n
  end

  # Foto de lo que R3m no debe tocar (V3): filas [contenedor, nombre, persistent_id, límites a 1 mm] de
  # todo grupo, instancia, cota y texto de los contenedores, bajando por grupos pero no por definiciones,
  # más la geometría suelta de cada grupo en una fila "(suelta)" con su conteo en lugar del id. De
  # Mobiliario, solo el persistent_id de cada instancia y grupo: T6 sí cambia sus límites. Sin cotas
  # de archivo ni fecha, para que dos fotos iguales den el mismo JSON. Devuelve el número de filas.
  GUARD_CONTAINERS = %w[Estructura Vidrios Azotea Terreno Abatimientos Textos Acotaciones].freeze
  def self.r3m_guard(path)
    require "json"
    require "fileutils"
    lim = lambda do |b|
      (b.min.to_a + b.max.to_a).map { |v| v.to_f.to_mm.round }
    end
    rows = []
    walk = lambda do |cname, ents|
      loose = Geom::BoundingBox.new
      nloose = 0
      ents.each do |e|
        case e
        when Sketchup::Edge, Sketchup::Face
          loose.add(e.bounds); nloose += 1
        when Sketchup::Group
          rows << [cname, e.name, e.persistent_id, lim.(e.bounds)]
          walk.(cname, e.entities)
        else
          name = e.respond_to?(:name) ? e.name : e.class.name.split("::").last
          rows << [cname, name, e.persistent_id, lim.(e.bounds)]
        end
      end
      rows << [cname, "(suelta)", nloose, lim.(loose)] if nloose > 0
    end
    tops = model.entities.grep(Sketchup::Group)
    GUARD_CONTAINERS.each do |c|
      g = tops.find { |e| e.name == c } or raise "r3m_guard: no hay contenedor #{c}"
      rows << [c, c, g.persistent_id, lim.(g.bounds)]
      walk.(c, g.entities)
    end
    pids = []
    mob = lambda do |ents|
      ents.each do |e|
        next unless e.respond_to?(:definition)
        pids << e.persistent_id
        mob.(e.entities) if e.is_a?(Sketchup::Group)
      end
    end
    mob.((tops.find { |e| e.name == "Mobiliario" } or raise "r3m_guard: no hay Mobiliario").entities)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, JSON.generate("filas" => rows.sort_by { |r| [r[0], r[2], r[1].to_s] }, "mobiliario" => pids.sort))
    rows.size
  end

  # Componente de pie, recargado: escala uniforme +s+, centrado en cx,cy, con la parte alta inclinada
  # +lean+ grados hacia -x (la cara +x mira hacia arriba y al oriente) y su punto más bajo en z. T7, cojines.
  def self.place_lean(defn, cx, cy, z, s, lean, name, ents, mt = nil)
    b = defn.bounds
    tc = Geom::Transformation.translation(ORIGIN - Geom::Point3d.new(b.center.x, b.center.y, b.center.z))
    t = Geom::Transformation.rotation(ORIGIN, Y_AXIS, -lean.degrees) * Geom::Transformation.scaling(s) * tc
    # Se calcula antes de insertar: agregar en el origen y luego mover con transform! dejó vencidos los
    # límites del grupo padre, y SketchUp dejó de dibujar y de tocar con rayos lo que quedaba fuera de ellos.
    caja = Geom::BoundingBox.new
    junta = lambda do |d, tr|
      d.entities.each do |e|
        if e.is_a?(Sketchup::Edge)
          caja.add(e.start.position.transform(tr))
          caja.add(e.end.position.transform(tr))
        elsif e.respond_to?(:definition)
          junta.(e.definition, tr * e.transformation)
        end
      end
    end
    junta.(defn, t)
    mover = Geom::Transformation.translation(pt(cx, cy, z) - Geom::Point3d.new(caja.center.x, caja.center.y, caja.min.z))
    i = ents.add_instance(defn, mover * t)
    i.name = name
    i.material = mt if mt
    i
  end

  # Fila de libros de pie sobre una repisa: n cajas de grueso 25 a 45 corridas a lo largo de y, alto 200 a
  # 280, fondo x0 -> x1, en +mats+ al azar. Si la suma no cabe en y0 -> y1, reduce el excedente sobre 25.
  # El azar sale de Kernel#rand: siembra con srand antes. Devuelve el ensamble.
  def self.books(ents, x0, x1, y0, y1, z, mats, n, name)
    g = assembly(ents, name)
    gr = Array.new(n) { 25 + rand * 20 }
    sobra = gr.sum - 25 * n
    disp = (y1 - y0) - 25 * n
    raise "HM.books #{name}: #{n} libros no caben en #{y1 - y0}" if disp < 0
    k = sobra > disp ? disp / sobra : 1.0
    y = y0
    gr.each_with_index do |t, i|
      t = 25 + (t - 25) * k
      box(g.entities, x0, y, z, x1, y + t, z + 200 + rand * 80, mats[rand(mats.size)], "Libro #{i + 1}") or raise "HM.books #{name}"
      y += t
    end
    g
  end

  # La definición +defn+ y todas las anidadas, sin repetir.
  def self.def_tree(defn, seen = {})
    return seen.keys if seen[defn]
    seen[defn] = true
    defn.entities.each { |e| def_tree(e.definition, seen) if e.respond_to?(:definition) }
    seen.keys
  end

  # Fija +hidden+ en todas las aristas de +defn+ y de sus anidadas; lo suave no cambia. Devuelve el conteo.
  def self.edges_hidden(defn, hidden)
    def_tree(defn).sum do |d|
      eds = d.entities.grep(Sketchup::Edge)
      eds.each { |e| e.hidden = hidden }
      eds.size
    end
  end

  # La API no tiene "Orientar caras". En cada lámina conectada de +defn+ y sus anidadas: la cara más
  # horizontal del vértice más alto mira hacia arriba, y el resto se propaga a lo largo de las aristas
  # compartidas (dos caras coherentes recorren su arista en sentidos opuestos). Devuelve cuántas volteó.
  def self.orient_outward(defn)
    flipped = 0
    def_tree(defn).each do |d|
      done = {}
      d.entities.grep(Sketchup::Face).each do |f0|
        next if done[f0]
        shell = f0.all_connected.grep(Sketchup::Face)
        top = shell.flat_map(&:vertices).uniq.max_by { |v| v.position.z }
        seed = (top.faces & shell).max_by { |f| f.normal.z.abs }
        if seed.normal.z < 0
          seed.reverse!
          flipped += 1
        end
        done[seed] = true
        cola = [seed]
        until cola.empty?
          f = cola.shift
          f.edges.each do |e|
            e.faces.each do |g|
              next if done[g]
              if e.reversed_in?(f) == e.reversed_in?(g)
                g.reverse!
                flipped += 1
              end
              done[g] = true
              cola << g
            end
          end
        end
      end
    end
    flipped
  end

  # ---- tela, revolución y capturas ----------------------------------------
  # Suaviza las aristas entre caras casi tangentes de +ge+, y deja visibles los quiebres de +deg+ o más.
  def self.soften(ge, deg = 50)
    lim = deg.degrees
    ge.grep(Sketchup::Edge).each do |e|
      fs = e.faces
      next unless fs.size == 2 && fs[0].normal.angle_between(fs[1].normal) < lim
      e.soft = true
      e.smooth = true
    end
  end

  # Lámina de tela como sólido cerrado, de triángulos: +grid+ es la cara interior, filas i a lo ancho y
  # columnas j a lo largo, [[x, y, z], ...] en mm. La cara exterior sale +thick+ por la normal de du x dv,
  # así que el orden de las filas decide de qué lado queda. +lines+: columnas j cuya costura se ve en la
  # cara exterior (un dobladillo). hm box = false. Devuelve el grupo.
  def self.cloth(ents, grid, thick, mt = nil, name = nil, lines: [])
    nu = grid.size
    nv = grid[0].size
    raise "HM.cloth #{name}: rejilla de #{nu} x #{nv}" if nu < 2 || nv < 2 || grid.any? { |r| r.size != nv }
    sub = lambda { |a, b| [a[0] - b[0], a[1] - b[1], a[2] - b[2]] }
    cross = lambda { |a, b| [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]] }
    outer = (0...nu).map do |i|
      (0...nv).map do |j|
        n = cross.(sub.(grid[[i + 1, nu - 1].min][j], grid[[i - 1, 0].max][j]),
                   sub.(grid[i][[j + 1, nv - 1].min], grid[i][[j - 1, 0].max]))
        l = Math.sqrt(n[0]**2 + n[1]**2 + n[2]**2)
        raise "HM.cloth #{name}: normal nula en #{i},#{j}" if l < 1e-9
        [grid[i][j][0] + n[0] / l * thick, grid[i][j][1] + n[1] / l * thick, grid[i][j][2] + n[2] / l * thick]
      end
    end
    g = ents.add_group
    ge = g.entities
    tri = lambda do |a, b, c|
      f = ge.add_face(pt(*a), pt(*b), pt(*c)) or raise "HM.cloth #{name}: sin cara"
      f.reverse! if f.normal.dot(Geom::Vector3d.new(*cross.(sub.(b, a), sub.(c, a)))) < 0
    end
    quad = lambda do |a, b, c, d|
      tri.(a, b, c)
      tri.(a, c, d)
    end
    (0...nu - 1).each do |i|
      (0...nv - 1).each do |j|
        quad.(outer[i][j], outer[i + 1][j], outer[i + 1][j + 1], outer[i][j + 1])
        quad.(grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j])
      end
      quad.(grid[i][0], grid[i + 1][0], outer[i + 1][0], outer[i][0])
      quad.(grid[i][nv - 1], outer[i][nv - 1], outer[i + 1][nv - 1], grid[i + 1][nv - 1])
    end
    (0...nv - 1).each do |j|
      quad.(grid[0][j], outer[0][j], outer[0][j + 1], grid[0][j + 1])
      quad.(grid[nu - 1][j], grid[nu - 1][j + 1], outer[nu - 1][j + 1], outer[nu - 1][j])
    end
    soften(ge)
    unless lines.empty?
      key = lambda { |p, q| [(p.x + q.x).to_mm.round(1), (p.y + q.y).to_mm.round(1), (p.z + q.z).to_mm.round(1)] }
      seam = {}
      lines.each { |j| (0...nu - 1).each { |i| seam[key.(pt(*outer[i][j]), pt(*outer[i + 1][j]))] = true } }
      ge.grep(Sketchup::Edge).each { |e| e.soft = false if seam[key.(e.start.position, e.end.position)] }
    end
    g.material = mt if mt
    g.name = name if name
    g.set_attribute("hm", "box", false)
    raise "HM.cloth #{name}: no quedó sólido" unless g.manifold?
    g
  end

  # Toalla doblada sobre una barra, como HM.cloth. p0 y p1: eje de la barra en los extremos del ancho de la
  # toalla, [x, y, z] mm. +out+: [dx, dy] unitario hacia el local, donde cae la hoja delantera; la trasera cae
  # hacia el muro. +r+: radio de la barra más la holgura. Caídas medidas desde el eje de la barra, con pliegues
  # que crecen hacia el dobladillo y solo se separan de la barra: hasta 2 x +amp+ en la delantera y 2 x +amp_back+
  # en la trasera. +skew+: cuánto se corre la trasera a lo ancho, para que asome por un lado. Con la trasera más
  # larga, su dobladillo asoma abajo: de frente se leen las dos hojas. Devuelve el grupo.
  def self.towel(ents, p0, p1, out, r, drop_front, drop_back, mt = nil, name = nil, thick: 5, seed: 1, amp: 7, amp_back: 3, skew: 8, nu: 13)
    # La fila avanza por du: du x +z debe mirar a +out+, o la cara exterior queda hacia la barra.
    p0, p1 = p1, p0 if (p1[1] - p0[1]) * out[0] - (p1[0] - p0[0]) * out[1] < 0
    w = Math.sqrt((p1[0] - p0[0])**2 + (p1[1] - p0[1])**2)
    rng = Random.new(seed)
    ph = Array.new(10) { rng.rand * 2 * Math::PI }
    waves = [w / 170.0, 1.1].max
    ease = lambda { |t| t = [[t, 0.0].max, 1.0].min; t * t * (3 - 2 * t) }
    fold = lambda do |u, d, drop, a, b, k|
      f = ease.((d - 35) / (drop * 0.55))
      k * f * (0.62 * (1 + Math.sin(2 * Math::PI * waves * u + ph[a])) + 0.38 * (1 + Math.sin(2 * Math::PI * waves * 1.9 * u + ph[b] + d * 0.006)))
    end
    rows = []       # [lado (1 delantera, -1 trasera, 0 arco), caída o ángulo]
    nf = 7
    rows << [1, drop_front] << [1, drop_front - 45]
    (1...nf).each { |k| rows << [1, (drop_front - 45) * (1 - k.to_f / nf)] }
    rows << [0, 0.0]
    (1..5).each { |k| rows << [0, 30.0 * k] }
    rows << [0, 180.0]
    (1...nf).each { |k| rows << [-1, (drop_back - 45) * k.to_f / nf] }
    rows << [-1, drop_back - 45] << [-1, drop_back]
    hem = lambda { |u, off| 5 * Math.sin(2 * Math::PI * 0.8 * u + ph[6 + off]) + 3 * Math.sin(2 * Math::PI * 2.1 * u + ph[7 + off]) }
    grid = (0...nu).map do |i|
      u = i.to_f / (nu - 1)
      rows.map do |side, val|
        s, z = 0, 0
        along = 0
        case side
        when 0
          s = r * Math.cos(val.degrees)
          z = r * Math.sin(val.degrees)
        else
          drop = side > 0 ? drop_front : drop_back
          d = val
          d += hem.(u, side > 0 ? 0 : 2) * ease.(val / drop)**4
          s = side * (r + 0.016 * val + fold.(u, val, drop, side > 0 ? 0 : 2, side > 0 ? 1 : 3, side > 0 ? amp : amp_back))
          z = -d
          edge = (2 * u - 1).abs**5
          along = -(2 * u - 1) * edge * 3 * ease.(val / drop)
          along += skew * ease.(val / drop) if side < 0
        end
        t = u + along / w
        [p0[0] + (p1[0] - p0[0]) * t + out[0] * s, p0[1] + (p1[1] - p0[1]) * t + out[1] * s, p0[2] + z]
      end
    end
    cloth(ents, grid, thick, mt, name, lines: [1, rows.size - 2])
  end

  # Sólido de revolución sobre el eje vertical por cx, cy (lo mismo que Follow Me, pero sin depender de la
  # selección). +profile+: [[radio, z], ...] mm de abajo hacia arriba por fuera, con radio 0 en los extremos
  # para cerrarlo. +tr+: Geom::Transformation de los puntos, para inclinar la pieza sin mover el grupo después
  # (docs/gotchas.md: transform! deja vencidos los límites). hm box = false. Devuelve el grupo.
  def self.revolve(ents, profile, cx, cy, mt = nil, name = nil, segs: 24, tr: nil)
    raise "HM.revolve #{name}: el perfil debe cerrar en el eje" unless profile.first[0].zero? && profile.last[0].zero?
    punto = lambda do |rad, z, a|
      p = pt(cx + rad * Math.cos(a), cy + rad * Math.sin(a), z)
      tr ? p.transform(tr) : p
    end
    g = ents.add_group
    ge = g.entities
    face = lambda do |*ps|
      f = ge.add_face(*ps) or raise "HM.revolve #{name}: sin cara"
      f.reverse! if f.normal.dot((ps[1] - ps[0]) * (ps[-1] - ps[0])) < 0
    end
    segs.times do |k|
      a0 = 2 * Math::PI * k / segs
      a1 = 2 * Math::PI * (k + 1) / segs
      profile.each_cons(2) do |(r0, z0), (r1, z1)|
        if r0.zero?
          face.(punto.(0, z0, a0), punto.(r1, z1, a1), punto.(r1, z1, a0))
        elsif r1.zero?
          face.(punto.(r0, z0, a0), punto.(r0, z0, a1), punto.(0, z1, a0))
        else
          face.(punto.(r0, z0, a0), punto.(r0, z0, a1), punto.(r1, z1, a1), punto.(r1, z1, a0))
        end
      end
    end
    soften(ge, 40)
    g.material = mt if mt
    g.name = name if name
    g.set_attribute("hm", "box", false)
    raise "HM.revolve #{name}: no quedó sólido" unless g.manifold?
    g
  end

  # Manzana de pocas caras, centrada en cx, cy, cz: cuerpo de revolución con sus dos hoyuelos y rabillo,
  # inclinada +tilt+ grados sobre el eje horizontal +axis+. Devuelve el ensamble.
  def self.apple(ents, cx, cy, cz, dia, mt, stem_mt, name, tilt: 0, axis: [1, 0, 0], segs: 10)
    r = dia / 2.0
    perfil = [[0, -0.86], [0.35, -0.94], [0.70, -0.78], [0.93, -0.38], [1.0, 0.12], [0.90, 0.62], [0.62, 0.92], [0.30, 0.90], [0, 0.72]]
    tr = Geom::Transformation.rotation(pt(cx, cy, cz), Geom::Vector3d.new(*axis), tilt.degrees)
    g = assembly(ents, name)
    revolve(g.entities, perfil.map { |a, b| [r * a, cz + r * b] }, cx, cy, mt, "Cuerpo", segs: segs, tr: tr)
    tallo = [[cx, cy, cz + 0.70 * r], [cx + 2, cy, cz + 0.70 * r + 8], [cx + 4, cy + 1, cz + 0.70 * r + 17]].map do |x, y, z|
      p = pt(x, y, z).transform(tr)
      [p.x.to_mm, p.y.to_mm, p.z.to_mm]
    end
    tube(g.entities, tallo, 4, stem_mt, "Rabillo", 5)
    g
  end

  # Captura de revisión a +path+ desde +eye+ hacia +target+ ([x, y, z] mm), sin cambiar escena ni etiquetas:
  # regresa la cámara al terminar. La escena activa sigue mandando en lo que se ve. Devuelve +path+.
  def self.shot(path, eye, target, fov: 55, w: 1280, h: 720)
    require "fileutils"
    FileUtils.mkdir_p(File.dirname(path))
    view = model.active_view
    c = view.camera
    antes = [c.eye, c.target, c.up, c.perspective?, c.perspective? ? c.fov : c.height]
    view.camera = Sketchup::Camera.new(pt(*eye), pt(*target), Z_AXIS, true, fov), 0
    view.refresh
    view.write_image(filename: path, width: w, height: h, antialias: true, transparent: false) or raise "HM.shot #{path}"
    path
  ensure
    if antes
      cam = Sketchup::Camera.new(antes[0], antes[1], antes[2], antes[3], antes[4]) if antes[3]
      unless antes[3]
        cam = Sketchup::Camera.new(antes[0], antes[1], antes[2], false)
        cam.height = antes[4]
      end
      view.camera = cam, 0
    end
  end

  # ---- safety ------------------------------------------------------------
  # Run a block as one undo step; aborts and reports on error.
  def self.op(name)
    model.start_operation(name, true)
    r = yield
    model.commit_operation
    r
  rescue => e
    model.abort_operation
    "ERR #{e.class}: #{e.message} | #{e.backtrace.first(3).join(' | ')}"
  end

  # Run a block (typically one HM.wall call) and stamp every group it added directly to the
  # given containers with attribute hm/id = +id+, so later rebuilds can find the spec row's
  # pieces (wall boxes, frames, leaves, panes) by id. Returns the block's result.
  def self.with_id(id, cnames = %w[Estructura Vidrios Terreno])
    before = cnames.to_h { |c| [c, container(c).grep(Sketchup::Group).to_a] }
    r = yield
    cnames.each do |c|
      (container(c).grep(Sketchup::Group).to_a - before[c]).each { |g| g.set_attribute("hm", "id", id) }
    end
    r
  end

  # Marca un grupo como elemento de un modelo estructural (structure-spec.md, "Organización"):
  # nombre "<ID> <descripción>" (descripción ASCII, docs/glosario.md 1.0), atributo hm/id = +id+ y,
  # si se da, el material en el grupo. Devuelve el grupo, p. ej.
  #   HM.elem(HM.box(ents, 0, 0, -800, 150, 12450, -300), "DD-W", "Dala de desplante de M-W", mt)
  def self.elem(g, id, desc, mt = nil)
    raise "HM.elem #{id}: no group" unless g.is_a?(Sketchup::Group)
    g.name = "#{id} #{desc}"
    g.set_attribute("hm", "id", id)
    g.material = mt if mt
    g
  end

  # La pieza de +cname+ con hm/id = +id+ cuyos límites son [x0, y0, z0, x1, y1, z1] (mm, ±1), o un error.
  # Para pintar después de HM.wall una pieza concreta de un muro (una jamba, el lecho de un cerramiento),
  # p. ej. HM.paint_face(HM.piece("CEN-N", [3450,7450,-300,3600,7550,3000]), :east, HM.m[:wall]).
  def self.piece(id, bx, cname = "Estructura")
    gs = container(cname).grep(Sketchup::Group).select do |g|
      next false unless g.get_attribute("hm", "id") == id
      b = g.bounds
      (b.min.to_a + b.max.to_a).map(&:to_mm).zip(bx).all? { |v, w| (v - w).abs <= 1 }
    end
    raise "HM.piece #{id} #{bx.inspect}: #{gs.size} piezas" unless gs.size == 1
    gs[0]
  end

  # Transformación a coordenadas del modelo de un grupo o instancia anidado en grupos.
  def self.world_tr(e)
    t = e.transformation
    p = e.parent
    while p.is_a?(Sketchup::ComponentDefinition) && (inst = p.instances.first)
      t = inst.transformation * t
      p = inst.parent
    end
    t
  end

  # Volumen (mm3) del traslape entre dos sólidos +a+ y +b+ (grupos o instancias, anidados o no), para
  # la verificación C4 de un modelo estructural. Copia los dos al nivel superior, los interseca y deshace
  # todo con abort_operation: el modelo queda igual. No llamar dentro de un HM.op. 0 si no se traslapan
  # (incluido el contacto cara contra cara); nil si alguno no es sólido.
  def self.overlap_mm3(a, b)
    model.start_operation("overlap", true)
    ca = model.entities.add_instance(a.definition, world_tr(a))
    cb = model.entities.add_instance(b.definition, world_tr(b))
    return nil unless ca.manifold? && cb.manifold?
    r = ca.intersect(cb)
    v = r && r.respond_to?(:volume) ? r.volume : 0
    v = 0 if v < 0
    (v * 25.4**3).round
  ensure
    model.abort_operation
  end

  # Todos los grupos de elemento (con hm/id) de un modelo estructural, buscando dentro de contenedores y
  # subgrupos sin bajar a los elementos (las partes de un HM.assembly no cuentan). Devuelve un arreglo.
  def self.elements(ents = model.entities)
    out = []
    ents.grep(Sketchup::Group).each do |g|
      g.get_attribute("hm", "id") ? out << g : out.concat(elements(g.entities))
    end
    out
  end

  # Sólidos hoja de un elemento: el grupo mismo, o las partes grupo de un HM.assembly.
  def self.leaf_solids(g)
    subs = g.entities.grep(Sketchup::Group)
    subs.empty? ? [g] : subs.flat_map { |s| leaf_solids(s) }
  end

  # Traslapes (C4) de +g+ contra +others+: [[id, mm3], ...] con volumen > +min+ mm3. Filtra por límites
  # (traslape estricto > 1 mm en los tres ejes) y mide con overlap_mm3 sobre los sólidos hoja; nil en mm3
  # si alguno no es sólido. No llamar dentro de un HM.op.
  def self.clashes(g, others, min: 0)
    b = g.bounds
    hits = []
    others.each do |o|
      next if o == g
      ob = o.bounds
      ov = (0..2).all? do |i|
        [b.max[i], ob.max[i]].min.to_mm - [b.min[i], ob.min[i]].max.to_mm > 1
      end
      next unless ov
      vols = leaf_solids(g).product(leaf_solids(o)).map { |a, c| overlap_mm3(a, c) }
      v = vols.include?(nil) ? nil : vols.sum
      hits << [o.get_attribute("hm", "id"), v] if v.nil? || v > min
    end
    hits
  end

  # Save the model, then a copy as model/<slug>-<tag>.skp next to it.
  def self.checkpoint(tag)
    raise "model has no path yet" if model.path.empty?
    model.save
    # En model/checkpoints/, ignorada por git: un punto de control es local, no historia.
    dir  = File.join(File.dirname(model.path), "checkpoints")
    Dir.mkdir(dir) unless File.directory?(dir)
    slug = File.basename(model.path, ".skp")
    copy = File.join(dir, "#{slug}-#{tag}.skp")
    model.save_copy(copy)
    copy
  end

  # ---- rótulos libres de traslapes (spec estructural S5: regla de traslape y regla de corte) ----
  # Rectángulos [x0, y0, x1, y1] en mm. Caja de un rótulo: 0.9 x h por carácter, de alto h.
  def self.caja_rotulo(str, cx, cy, h)
    w = 0.9 * h * str.length
    [cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2]
  end

  def self.rect_traslapa?(a, b)
    a[0] < b[2] && a[2] > b[0] && a[1] < b[3] && a[3] > b[1]
  end

  # Rectángulos en planta (bbox, mm) de los grupos con atributo hm/id visibles en la escena (etiqueta propia y
  # las de sus contenedores visibles según +ocultas+, nombres de etiqueta) cuyo z0 < +z+ < z1: lo que el
  # relleno de corte del plano z cubre. Devuelve [[id, rect], ...].
  def self.cruzan_plano(z, ocultas)
    out = []
    rec = lambda do |ents, vis|
      ents.each do |e|
        next unless e.is_a?(Sketchup::Group)
        v = vis && !ocultas.include?(e.layer.name) && e.visible?
        id = e.get_attribute("hm", "id")
        if id
          b = e.bounds
          if v && b.min.z.to_mm < z && b.max.z.to_mm > z
            out << [id, [b.min.x.to_mm, b.min.y.to_mm, b.max.x.to_mm, b.max.y.to_mm]]
          end
        else
          rec.call(e.entities, v)
        end
      end
    end
    rec.call(model.entities, true)
    out
  end

  # Coloca el rótulo +str+ de h mm lo más cerca posible de (cx, cy) sin tocar +obstaculos+ (rects, sin
  # ensanchar) ni los rótulos de +colocados+ (rects, ensanchados +ens+ mm en x). Primero se recorre a lo largo
  # del eje largo de su elemento +elem+ (rect), luego sale k x 1.6 h perpendicular, primero hacia +interior+
  # [x, y]. Registra el rótulo en +colocados+ y devuelve [x, y, movido?].
  def self.posicion_libre(str, cx, cy, h, elem, obstaculos, colocados, interior: [4890, 6250], ens: 60, paso: 25)
    ex0, ey0, ex1, ey1 = elem
    primero_x = (ex1 - ex0) >= (ey1 - ey0) - 1
    libre = lambda do |x, y|
      r = caja_rotulo(str, x, y, h)
      rw = [r[0] - ens, r[1], r[2] + ens, r[3]]
      obstaculos.none? { |o| rect_traslapa?(r, o) } && colocados.none? { |c| rect_traslapa?(rw, c) }
    end
    # Eje largo primero; si no hay lugar, el otro (elementos casi cuadrados, castillos).
    [primero_x, !primero_x].each do |largo_x|
      lo, hi = largo_x ? [ex0, ex1] : [ey0, ey1]
      c0 = largo_x ? cx : cy
      shifts = [0]
      k = 1
      while c0 + k * paso <= hi || c0 - k * paso >= lo
        shifts << k * paso if c0 + k * paso <= hi
        shifts << -k * paso if c0 - k * paso >= lo
        k += 1
      end
      perp0 = largo_x ? cy : cx
      inte = largo_x ? interior[1] : interior[0]
      s1 = inte >= perp0 ? 1 : -1
      perps = [0]
      (1..8).each { |n| perps << s1 * n * 1.6 * h << -s1 * n * 1.6 * h }
      perps.each do |p|
        shifts.each do |s|
          x, y = largo_x ? [cx + s, cy + p] : [cx + p, cy + s]
          if libre.call(x, y)
            colocados << caja_rotulo(str, x, y, h)
            return [x, y, !(s == 0 && p == 0)]
          end
        end
      end
    end
    colocados << caja_rotulo(str, cx, cy, h)
    [cx, cy, nil]
  end
end
