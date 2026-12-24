import SwiftUI

extension VehicleBlueprint {
  static let motorcycle: VehicleBlueprint = {
    let tank = Path(svg: "M 206 92 C 212 68 238 56 272 57 C 300 58 316 70 320 88 C 300 98 248 106 216 104 Z")
    let tail = Path(svg: "M 88 82 C 104 74 132 76 152 84 L 206 100 L 196 118 C 160 116 122 104 96 95 C 88 92 84 86 88 82 Z")
    let fender = Path(svg:
      "M 308 124 C 318 104 338 93 362 94 C 384 95 400 105 410 122 L 401 124 C 390 110 375 104 359 104 C 341 104 327 111 317 126 Z")
    let cover = Path(svg: "M 176 112 L 220 108 L 214 142 L 186 140 Z")
    var painted = Path()
    for part in [tank, tail, fender, cover] { painted.addPath(part) }

    var drawing = VehicleBlueprint(
      wheels: [Wheel(120, 50, .spoked), Wheel(360, 50, .spoked)],
      headlight: Path(svg: "M 340 65 C 350 68 355 76 353 84 C 351 91 345 95 338 95 C 344 86 345 74 340 65 Z"),
      taillight: Path(svg: "M 84 82 L 98 79 L 100 90 L 88 91 Z"), painted: painted)
    drawing.inFrontOfWheels = Sketch { sketch in
      // Swingarm, engine and exhaust
      sketch.line(Path(svg: "M 122 155 L 218 146"), 11, .darkMetal)
      sketch.fill(Path(svg: "M 210 106 L 300 100 L 306 122 L 294 168 L 236 174 L 208 158 Z"), .trim)
      sketch.fill(Path(svg: "M 232 104 L 292 100 L 296 134 L 238 138 Z"), .darkMetal)
      sketch.line(Path(svg: "M 236 112 L 292 108 M 237 120 L 293 116 M 238 128 L 294 124"), 3, .trim)
      sketch.fill(.circle(252, 154, 17), .darkMetal)
      sketch.fill(.circle(252, 154, 10), .metal)
      sketch.line(Path(svg: "M 296 128 C 312 146 304 172 276 176 L 190 176"), 8, .metal)
      sketch.fill(Path(svg: "M 104 160 L 196 168 L 196 184 L 108 182 C 100 180 98 164 104 160 Z"), .darkMetal)
      sketch.line(Path(svg: "M 112 168 L 184 174"), 2.5, .metal, opacity: 0.6)
      sketch.line(Path(svg: "M 182 112 L 164 146"), 6, .metal)
      // Fork, handlebar and mirror
      sketch.line(Path(svg: "M 318 62 L 358 155"), 8, .metal)
      sketch.line(Path(svg: "M 326 82 L 344 122"), 12, .darkMetal)
      sketch.line(Path(svg: "M 318 64 C 312 52 300 46 284 46"), 6, .trim)
      sketch.line(Path(svg: "M 292 46 L 274 47"), 9, .seat)
      sketch.line(Path(svg: "M 306 50 L 300 28"), 3, .trim)
      sketch.fill(Path(svg: "M 286 18 C 296 14 308 16 312 24 C 308 32 294 34 286 30 Z"), .trim)
      // Paint
      sketch.fill(cover, .shade)
      sketch.fill(tail, .paint)
      sketch.fill(fender, .paint)
      sketch.fill(tank, .paint)
      sketch.inside(tank) { inner in
        inner.fill(Path(svg: "M 200 92 C 240 98 290 92 326 78 L 326 112 L 200 112 Z"), .shade)
        inner.line(Path(svg: "M 226 78 C 244 66 276 62 304 72"), 3, .light, opacity: 0.8)
      }
      sketch.inside(tail) { inner in inner.line(Path(svg: "M 98 84 C 120 80 150 86 196 102"), 2.5, .light, opacity: 0.8) }
      for part in [tank, tail, fender] { sketch.line(part, 1.5, .seam, opacity: 0.55) }
      // Seat and lamp housing
      sketch.fill(Path(svg: "M 122 76 C 140 70 176 74 212 90 L 208 104 C 180 100 150 92 126 86 C 118 84 116 79 122 76 Z"), .seat)
      sketch.fill(Path(svg: "M 318 64 C 330 58 346 62 352 74 C 354 86 346 96 334 98 C 322 96 316 86 316 76 Z"), .trim)
    }
    return drawing
  }()

  static let scooter: VehicleBlueprint = {
    let rear = Path(svg:
      """
      M 82 132 C 80 110 96 97 122 95 L 208 98 C 222 100 226 112 222 126 L 212 156 C 207 168 196 174 180 174
      C 178 148 158 134 134 135 C 112 136 98 146 92 158 C 86 152 83 142 82 132 Z
      """)
    let shield = Path(svg:
      """
      M 284 176 C 278 172 278 166 280 156 C 284 122 292 88 302 60 C 316 58 328 66 331 80
      C 335 108 330 140 320 162 C 314 172 302 177 284 176 Z
      """)
    let fender = Path(svg:
      "M 316 170 C 314 148 330 133 354 133 C 377 134 391 147 394 164 L 385 165 C 378 151 367 145 353 145 C 338 146 328 155 326 170 Z")
    let head = Path(svg: "M 290 54 C 292 40 306 34 322 38 C 334 42 339 52 335 62 C 330 70 312 72 300 69 C 292 67 289 61 290 54 Z")
    var painted = Path()
    for part in [rear, shield, fender, head] { painted.addPath(part) }

    var drawing = VehicleBlueprint(
      wheels: [Wheel(136, 33, .scooter), Wheel(354, 33, .scooter)],
      headlight: Path(svg: "M 322 40 C 333 43 338 51 335 60 C 332 65 326 67 320 67 C 325 58 326 48 322 40 Z"),
      taillight: Path(svg: "M 82 118 C 84 110 88 105 95 101 L 99 116 L 84 128 Z"), painted: painted)
    drawing.behindWheels = Sketch { sketch in sketch.line(Path(svg: "M 322 92 L 354 172"), 9, .darkMetal) }
    drawing.inFrontOfWheels = Sketch { sketch in
      sketch.line(Path(svg: "M 136 172 L 200 166"), 13, .darkMetal)
      sketch.fill(Path(svg: "M 92 172 L 176 176 L 176 188 L 98 186 C 90 184 88 176 92 172 Z"), .trim)
      sketch.line(Path(svg: "M 104 179 L 168 182"), 2.5, .metal, opacity: 0.6)
      sketch.fill(Path(svg: "M 196 176 L 290 176 L 290 160 L 214 160 Z"), .trim)
      sketch.fill(rear, .paint)
      sketch.inside(rear) { inner in
        inner.fill(Path(svg: "M 70 126 C 130 118 190 122 230 134 L 230 190 L 70 190 Z"), .shade)
        inner.line(Path(svg: "M 88 112 C 120 104 180 104 220 112"), 2.5, .light, opacity: 0.8)
      }
      sketch.line(Path(svg: "M 206 126 L 196 158"), 2, .seam, opacity: 0.6)
      sketch.fill(fender, .paint)
      sketch.fill(shield, .paint)
      sketch.inside(shield) { inner in
        inner.fill(Path(svg: "M 270 50 L 300 50 C 292 90 290 140 296 190 L 270 190 Z"), .shade)
        inner.line(Path(svg: "M 318 68 C 326 96 322 134 312 158"), 3, .light, opacity: 0.8)
      }
      // Seat and grab rail
      sketch.fill(
        Path(svg: "M 92 92 C 92 80 106 76 126 76 C 160 74 198 78 216 90 C 220 97 215 102 208 102 L 104 100 C 96 100 92 97 92 92 Z"),
        .seat)
      sketch.line(Path(svg: "M 96 78 L 78 74 M 100 88 L 80 84"), 4, .darkMetal)
      // Handlebar, mirror and lamp housing
      sketch.line(Path(svg: "M 304 48 C 296 42 286 42 276 46"), 6, .trim)
      sketch.line(Path(svg: "M 284 43 L 268 48"), 9, .seat)
      sketch.line(Path(svg: "M 306 40 L 298 18"), 3, .trim)
      sketch.fill(Path(svg: "M 284 8 C 294 4 306 6 310 14 C 306 22 292 24 284 20 Z"), .trim)
      sketch.fill(head, .paint)
      for part in [rear, shield, fender, head] { sketch.line(part, 1.5, .seam, opacity: 0.55) }
    }
    return drawing
  }()
}
