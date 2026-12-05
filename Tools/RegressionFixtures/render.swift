import AppKit
import CoreText
import ImageIO
import UniformTypeIdentifiers
let root = URL(fileURLWithPath: CommandLine.arguments[1])
let spec = try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent("tools/render_spec.json"))) as! [[String:Any]]
func color(_ hex:String)->CGColor {
 let v=UInt32(hex.dropFirst(),radix:16)!
 return CGColor(red:CGFloat((v>>16)&255)/255,green:CGFloat((v>>8)&255)/255,blue:CGFloat(v&255)/255,alpha:1)
}
func rect(_ r:CGRect)->[Double] { [Double(r.minX),Double(r.minY),Double(r.width),Double(r.height)] }
var audit:[[String:Any]]=[]
for original in spec {
 var item=original
 let w=item["width"] as! Int, h=item["height"] as! Int
 let ctx=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
 ctx.setFillColor(color(item["background"] as! String));ctx.fill(CGRect(x:0,y:0,width:w,height:h))
 ctx.setShouldAntialias(true)
 var blocks=item["blocks"] as! [[String:Any]]
 for i in blocks.indices {
  var block=blocks[i]
  let x=(block["x"] as! NSNumber).doubleValue, y=(block["y"] as! NSNumber).doubleValue
  let size=(block["font_size_px"] as! NSNumber).doubleValue
  let font=CTFontCreateWithName(block["font"] as! CFString,size,nil)
  var cursor=y, boxes:[[Double]]=[], inks:[[Double]]=[], runs:[[String:Any]]=[]
  var union=CGRect.null
  for text in block["lines"] as! [String] {
   let attr=NSAttributedString(string:text,attributes:[.font:font,.foregroundColor:color(item["foreground"] as! String)])
   let line=CTLineCreateWithAttributedString(attr)
   var ascent:CGFloat=0, descent:CGFloat=0, leading:CGFloat=0
   let width=CTLineGetTypographicBounds(line,&ascent,&descent,&leading)
   let layout=CGRect(x:x,y:cursor,width:width,height:ascent+descent)
   precondition(layout.minX>=0 && layout.minY>=0 && layout.maxX<=CGFloat(w) && layout.maxY<=CGFloat(h), "Clipped line in \(item["id"]!)")
   let baseline=CGFloat(h)-cursor-ascent
   ctx.textPosition=CGPoint(x:x,y:baseline)
   let ink=CTLineGetImageBounds(line,ctx)
   // Image bounds are in context coordinates, including the current text position.
   let inkTop=CGRect(x:ink.minX,y:CGFloat(h)-ink.maxY,width:ink.width,height:ink.height)
   precondition(inkTop.minX>=0 && inkTop.minY>=0 && inkTop.maxX<=CGFloat(w) && inkTop.maxY<=CGFloat(h), "Clipped ink")
   for run in CTLineGetGlyphRuns(line) as! [CTRun] {
    let count=CTRunGetGlyphCount(run)
    var glyphs=[CGGlyph](repeating:0,count:count);CTRunGetGlyphs(run,CFRange(location:0,length:0),&glyphs)
    precondition(!glyphs.contains(0),"Missing glyph in \(item["id"]!)")
    let attrs=CTRunGetAttributes(run) as NSDictionary
    let actual=attrs[kCTFontAttributeName] as! CTFont
    runs.append(["font":CTFontCopyPostScriptName(actual) as String,"glyph_count":count,"missing_glyphs":0])
   }
   CTLineDraw(line,ctx)
   boxes.append(rect(layout));inks.append(rect(inkTop));union=union.union(layout)
   cursor += Double(ascent+descent)+(block["line_spacing_px"] as! NSNumber).doubleValue
  }
  block["line_boxes_px"]=boxes;block["ink_boxes_px"]=inks;block["bounds_px"]=rect(union);block["actual_font_runs"]=runs
  blocks[i]=block
 }
 item["blocks"]=blocks
 let image=ctx.makeImage()!
 let dest=CGImageDestinationCreateWithURL(root.appendingPathComponent(item["image"] as! String) as CFURL,UTType.png.identifier as CFString,1,nil)!
 CGImageDestinationAddImage(dest,image,nil);precondition(CGImageDestinationFinalize(dest))
 let data=try JSONSerialization.data(withJSONObject:item,options:[.prettyPrinted,.sortedKeys,.withoutEscapingSlashes])
 try data.write(to:root.appendingPathComponent(item["expectation"] as! String))
 audit.append(["id":item["id"]!,"width":w,"height":h,"missing_glyphs":0,"clipped_lines":0])
}
try JSONSerialization.data(withJSONObject:audit,options:[.prettyPrinted,.sortedKeys]).write(to:root.appendingPathComponent("render_audit.json"))
print("Rendered \(spec.count) PNGs; no missing glyphs or clipped text.")
