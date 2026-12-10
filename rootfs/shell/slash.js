// The slash of the "off" icons (WifiIcon, CellIcon, BtIcon), in their
// 16 x 16 box: drawn up to p (0 .. 1), with a gap cut around it so it
// reads over the icon (gap false: no cut, for an icon that dims instead).
function draw(ctx, p, gap = true) {
    if (p <= 0.01) return
    ctx.globalAlpha = 1
    ctx.lineCap = "round"
    ctx.beginPath()
    ctx.moveTo(2.6, 2.6)
    ctx.lineTo(2.6 + 10.8 * p, 2.6 + 11.4 * p)
    if (gap) {
        ctx.globalCompositeOperation = "destination-out"
        ctx.lineWidth = 3.5
        ctx.stroke()
        ctx.globalCompositeOperation = "source-over"
    }
    ctx.lineWidth = 1.5
    ctx.stroke()
}
