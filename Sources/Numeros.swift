import SwiftUI
import AppKit

/// Un número que, al cambiar, hace rodar solo las cifras que cambian (hacia arriba si sube, hacia abajo si baja).
/// Cada carácter es una capa de Core Animation: macOS anima el cambio por su cuenta, sin que el panel
/// entero se redibuje, así que casi no gasta procesador.
struct NumeroAnimado: NSViewRepresentable {
    enum Fuente { case grande, fila }

    let texto: String
    let fuente: Fuente
    var color: NSColor = .labelColor
    var aLaDerecha = false

    func makeNSView(context: Context) -> VistaNumero { VistaNumero() }

    func updateNSView(_ v: VistaNumero, context: Context) {
        v.mostrar(texto, fuente: fuente == .grande ? VistaNumero.grande : VistaNumero.fila,
                  color: color, aLaDerecha: aLaDerecha)
    }

    func sizeThatFits(_ propuesta: ProposedViewSize, nsView v: VistaNumero, context: Context) -> CGSize? {
        let n = v.tamanoNatural
        return CGSize(width: min(n.width, propuesta.width ?? n.width), height: n.height)
    }
}

final class VistaNumero: NSView {
    static let grande: NSFont = {
        let base = NSFont.systemFont(ofSize: NSFont.preferredFont(forTextStyle: .title3).pointSize, weight: .semibold)
        let d = (base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor).cifrasIguales
        return NSFont(descriptor: d, size: base.pointSize) ?? base
    }()
    static let fila: NSFont = {
        let base = NSFont.preferredFont(forTextStyle: .callout)
        return NSFont(descriptor: base.fontDescriptor.cifrasIguales, size: base.pointSize) ?? base
    }()

    private var capas: [CATextLayer] = []
    private var texto = ""
    private var fuente = VistaNumero.fila
    private var color = NSColor.labelColor
    private var aLaDerecha = false
    private(set) var tamanoNatural = CGSize(width: 1, height: 1)

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
    }

    required init?(coder: NSCoder) { fatalError() }

    func mostrar(_ nuevo: String, fuente f: NSFont, color c: NSColor, aLaDerecha derecha: Bool) {
        let mismoEstilo = f == fuente && c == color && derecha == aLaDerecha
        guard nuevo != texto || !mismoEstilo || capas.isEmpty else { return }
        let viejo = texto
        texto = nuevo; fuente = f; color = c; aLaDerecha = derecha

        let animar = mismoEstilo && !viejo.isEmpty && window != nil
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let a = Array(viejo), b = Array(nuevo)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if animar && a.count == b.count && capas.count == b.count {
            // Misma longitud: solo ruedan las cifras distintas.
            let sube = (numero(nuevo) ?? 0) >= (numero(viejo) ?? 0)
            for i in b.indices where a[i] != b[i] {
                let t = CATransition()
                t.type = .push
                t.subtype = sube ? .fromTop : .fromBottom   // (la vista está volteada: «fromTop» entra por abajo)
                t.duration = 0.3
                t.timingFunction = CAMediaTimingFunction(name: .easeOut)
                capas[i].add(t, forKey: "cifra")
                capas[i].string = atributos(String(b[i]))
            }
        } else {
            // Cambia la longitud (por ejemplo, de 9 % a 10 %): se rehace y se funde.
            capas.forEach { $0.removeFromSuperlayer() }
            capas = b.map { ch in
                let c = CATextLayer()
                c.contentsScale = window?.backingScaleFactor ?? 2
                c.string = atributos(String(ch))
                layer?.addSublayer(c)
                return c
            }
            if animar {
                let t = CATransition()
                t.type = .fade
                t.duration = 0.25
                layer?.add(t, forKey: "texto")
            }
        }
        colocar()
        CATransaction.commit()
        let antes = tamanoNatural
        tamanoNatural = (nuevo as NSString).size(withAttributes: [.font: fuente])
        tamanoNatural.width = ceil(tamanoNatural.width); tamanoNatural.height = ceil(tamanoNatural.height)
        if antes != tamanoNatural { invalidateIntrinsicContentSize() }
    }

    override var intrinsicContentSize: NSSize { tamanoNatural }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        colocar()
        CATransaction.commit()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        capas.forEach { $0.contentsScale = window?.backingScaleFactor ?? 2 }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        for (c, ch) in zip(capas, texto) { c.string = atributos(String(ch)) }
    }

    /// Pone cada carácter en su sitio; si no cabe, lo encoge un poco (como hacía el texto antes).
    private func colocar() {
        let alto = tamanoNatural.height
        var x: CGFloat = 0
        var marcos: [CGRect] = []
        for ch in texto {
            let w = (String(ch) as NSString).size(withAttributes: [.font: fuente]).width
            marcos.append(CGRect(x: x, y: 0, width: w, height: alto))
            x += w
        }
        let escala = min(1, bounds.width > 0 && x > 0 ? bounds.width / x : 1)
        let desplazar = aLaDerecha ? bounds.width - x * escala : 0
        layer?.sublayerTransform = CATransform3DConcat(CATransform3DMakeScale(escala, escala, 1),
                                                        CATransform3DMakeTranslation(desplazar, (bounds.height - alto * escala) / 2, 0))
        for (c, m) in zip(capas, marcos) { c.frame = m }
    }

    private func atributos(_ s: String) -> NSAttributedString {
        var cg = color.cgColor
        effectiveAppearance.performAsCurrentDrawingAppearance { cg = color.cgColor }
        return NSAttributedString(string: s, attributes: [.font: fuente, .foregroundColor: NSColor(cgColor: cg) ?? color])
    }

    private func numero(_ s: String) -> Double? {
        Double(s.filter { $0.isNumber || $0 == "," || $0 == "." }.replacingOccurrences(of: ",", with: "."))
    }
}

private extension NSFontDescriptor {
    /// Cifras del mismo ancho, para que los números no bailen.
    var cifrasIguales: NSFontDescriptor {
        addingAttributes([.featureSettings: [[
            NSFontDescriptor.FeatureKey.typeIdentifier: kNumberSpacingType,
            NSFontDescriptor.FeatureKey.selectorIdentifier: kMonospacedNumbersSelector,
        ]]])
    }
}
