#!/usr/bin/env python3
"""Authored pixel tiles for the Blender Warden: one deterministic 256px atlas.

The 64px cells have a 2px extruded gutter and 60px usable interiors. Details use
small, deliberate colour ramps; weathering follows seams, fittings and corners.
Run with the repository as cwd, or pass --output and --review directories.
"""
from __future__ import annotations

import argparse
import json
import tempfile
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageColor

TILE = 64
GUTTER = 2
USABLE = 60
NAMES = (
    "ivory_plate", "ivory_brick", "slate_roof", "dark_iron",
    "red_plate", "brass", "timber", "mechanical",
    "amber_lancet", "cockpit_glass", "heraldry", "engine_cyan",
    "hull_side", "deck", "engine_casing", "warm_window_strip",
)
IVORY = ["#655f56", "#81776a", "#a2957e", "#b8aa8e", "#ccbea1", "#e1d3b2"]
IRON = ["#1e2529", "#30393d", "#465054", "#5b6261", "#78827f"]
SLATE = ["#252c36", "#38424d", "#4b5560", "#68717a", "#92918a"]
RED = ["#46282c", "#62312f", "#7e3d32", "#9d5542", "#bc7b5c"]
BRASS = ["#493b2b", "#70563a", "#967347", "#ba965c", "#ddbc79"]
WOOD = ["#302c2a", "#453a31", "#64503b", "#806447", "#a38256"]
AMBER = ["#472b20", "#855020", "#ba711d", "#df9d26", "#f4c64f", "#ffe795"]
CYAN = ["#123943", "#176071", "#218da0", "#43bac4", "#8cddd7", "#d5f1dc"]


def rect(d, box, color):
    d.rectangle(tuple(int(v) for v in box), fill=color)


def line(d, points, color, width=1):
    d.line(points, fill=color, width=width)


def panel(d, box, ramp, bevel=1):
    x0, y0, x1, y1 = box
    rect(d, box, ramp[2])
    for inset in range(bevel):
        line(d, [(x0+inset, y1-inset), (x0+inset, y0+inset), (x1-inset, y0+inset)], ramp[min(4, len(ramp)-1)])
        line(d, [(x1-inset, y0+inset+1), (x1-inset, y1-inset), (x0+inset+1, y1-inset)], ramp[0])


def rivet(d, x, y, dark=BRASS[0], light=BRASS[3]):
    rect(d, (x-1, y-1, x+1, y+1), dark)
    rect(d, (x-1, y-1, x, y), light)


def chips(d, ramp, offsets=0):
    # Sparse L-shaped edge strikes. Positions are designed, never white noise.
    for x, y, length in [(2, 5, 5), (14, 1, 4), (38, 2, 6), (56, 20, 3), (4, 42, 3), (48, 57, 5)]:
        yy = min(58, y + offsets)
        line(d, [(x, yy), (min(58, x+length), yy)], ramp[1])
        line(d, [(x, yy+1), (min(58, x+length-1), yy+1)], ramp[-1])


def ivory_plate():
    im = Image.new("RGB", (60, 60), IVORY[3]); d = ImageDraw.Draw(im)
    for box in [(0,0,29,28), (31,0,59,28), (0,30,29,59), (31,30,59,59)]:
        panel(d, box, IVORY)
        x0,y0,x1,y1=box
        rect(d, (x0+3,y0+3,x1-3,y1-3), IVORY[3])
        line(d, [(x0+5,y1-4),(x1-4,y1-4)], IVORY[2])
    for x,y in [(3,3),(26,3),(34,3),(56,3),(3,26),(56,26),(3,34),(56,34),(3,56),(26,56),(34,56),(56,56)]:
        rivet(d,x,y,IVORY[1],IVORY[4])
    line(d, [(6,8),(11,8)], IVORY[4]); line(d, [(36,47),(42,47)], IVORY[4])
    line(d, [(8,25),(13,25)], IVORY[1]); line(d, [(8,26),(12,26)], IVORY[4])
    line(d, [(43,3),(48,3)], IVORY[1]); line(d, [(44,4),(47,4)], IVORY[5])
    return im


def ivory_brick():
    im = Image.new("RGB", (60,60), IVORY[1]); d=ImageDraw.Draw(im)
    for row in range(5):
        y=row*12; shift=-15 if row%2 else 0
        for col in range(3):
            x=shift+col*30
            base=IVORY[3 if (row+col)%3 else 2]
            rect(d,(x+1,y+1,x+28,y+10),base)
            line(d,[(x+2,y+1),(x+27,y+1)],IVORY[4])
            line(d,[(x+1,y+2),(x+1,y+9)],IVORY[4])
            line(d,[(x+3,y+9),(x+27,y+9)],IVORY[2])
            if (row*3+col)%4==0:
                line(d,[(x+18,y+2),(x+22,y+2)],IVORY[5])
                line(d,[(x+4,y+10),(x+8,y+10)],IVORY[0])
    # Shallow stone carving/chips; broad block variation carries the material.
    line(d,[(25,25),(27,28),(27,32)],IVORY[1])
    line(d,[(26,25),(28,28),(28,31)],IVORY[4])
    return im


def slate_roof():
    im=Image.new("RGB",(60,60),SLATE[0]); d=ImageDraw.Draw(im)
    for row in range(6):
        y=row*10; shift=-10 if row%2 else 0
        for col in range(4):
            x=shift+col*20
            rect(d,(x+1,y+1,x+18,y+8),SLATE[1+(row+col)%2])
            line(d,[(x+2,y+1),(x+17,y+1)],SLATE[3])
            line(d,[(x+2,y+2),(x+2,y+7)],SLATE[2])
            line(d,[(x+3,y+8),(x+18,y+8)],SLATE[0])
            if (row+col)%5==0:
                line(d,[(x+10,y+2),(x+14,y+2)],SLATE[4])
                line(d,[(x+9,y+7),(x+11,y+7)],SLATE[0])
    return im


def dark_iron():
    im=Image.new("RGB",(60,60),IRON[1]); d=ImageDraw.Draw(im)
    for box in [(1,1,28,58),(31,1,58,58)]:
        panel(d,box,IRON)
        x0,y0,x1,y1=box
        rect(d,(x0+2,y0+3,x1-2,y1-3),IRON[1])
        line(d,[(x0+3,y0+4),(x0+3,y1-4)],IRON[2])
        for y in (6,30,53): rivet(d,x0+5,y,IRON[0],IRON[3]); rivet(d,x1-4,y,IRON[0],IRON[3])
    for y in (15,43):
        rect(d,(4,y,55,y+3),IRON[0]); line(d,[(6,y),(53,y)],IRON[3])
    line(d,[(10,7),(17,7)],IRON[2]); line(d,[(37,34),(43,34)],IRON[3])
    return im


def red_plate():
    im=Image.new("RGB",(60,60),RED[2]); d=ImageDraw.Draw(im)
    for box in [(1,1,28,58),(31,1,58,58)]:
        panel(d,box,RED)
        x0,y0,x1,y1=box
        rect(d,(x0+3,y0+3,x1-3,y1-3),RED[2])
        line(d,[(x0+4,y0+4),(x1-4,y0+4)],RED[3])
        for y in (5,54): rivet(d,x0+4,y,RED[0],RED[4]); rivet(d,x1-4,y,RED[0],RED[4])
    for x,y,length in [(4,13,6),(23,41,4),(35,4,8),(48,56,6)]:
        line(d,[(x,y),(x+length,y)],IVORY[1]); line(d,[(x,y+1),(x+length-1,y+1)],IVORY[3])
    line(d,[(7,40),(7,49)],RED[1]); line(d,[(8,41),(8,48)],RED[3])
    return im


def brass():
    im=Image.new("RGB",(60,60),BRASS[2]); d=ImageDraw.Draw(im)
    for x in (0,20,40):
        rect(d,(x,0,x+1,59),BRASS[0]); line(d,[(x+2,0),(x+2,59)],BRASS[4]); rect(d,(x+18,0,x+19,59),BRASS[1])
        for y in (6,30,54): rivet(d,x+10,y,BRASS[0],BRASS[4])
    for y in (0,29,58):
        rect(d,(0,y,59,y+1),BRASS[0]); line(d,[(1,y+2),(58,y+2)],BRASS[3])
    # Tarnish clings to seams, with a few restrained oxidised pixels.
    for x,y in [(3,24),(3,25),(22,44),(23,44),(42,10),(43,10),(43,11),(56,56)]:
        rect(d,(x,y,x+1,y+2),"#536554")
    return im


def timber():
    im=Image.new("RGB",(60,60),WOOD[1]); d=ImageDraw.Draw(im)
    for col in range(5):
        x=col*12
        rect(d,(x+1,0,x+10,59),WOOD[2 if col%2 else 1])
        line(d,[(x+1,0),(x+1,59)],WOOD[3]); line(d,[(x+10,0),(x+10,59)],WOOD[0])
        line(d,[(x+5,5),(x+5,18),(x+4,23),(x+4,44)],WOOD[0])
        line(d,[(x+6,7),(x+6,18),(x+5,24),(x+5,42)],WOOD[2])
        if col%2==0:
            d.ellipse((x+3,29,x+7,34),outline=WOOD[0]); rect(d,(x+5,31,x+5,32),WOOD[4])
    for y in (2,49):
        panel(d,(0,y,59,y+6),IRON)
        rect(d,(1,y+2,58,y+4),IRON[1])
        for x in (5,20,39,54): rivet(d,x,y+3,IRON[0],BRASS[2])
    return im


def mechanical():
    im=Image.new("RGB",(60,60),IRON[0]); d=ImageDraw.Draw(im)
    panel(d,(1,1,58,58),IRON,2)
    for y in range(8,39,5):
        rect(d,(8,y,51,y+2),IRON[0]); line(d,[(9,y),(50,y)],IRON[3]); line(d,[(10,y+1),(50,y+1)],IRON[1])
    panel(d,(8,44,29,53),BRASS)
    rect(d,(12,47,24,49),IRON[0]); rect(d,(13,47,19,48),RED[2])
    for x in (38,46,53): rivet(d,x,49,IRON[0],BRASS[3])
    for x,y in ((5,5),(54,5),(5,54),(54,54)): rivet(d,x,y,IRON[0],BRASS[3])
    return im


def arch_points(x0,y0,x1,y1,inset=0):
    cx=(x0+x1)//2
    return [(x0+inset,y1-inset),(x0+inset,y0+18+inset),(x0+7+inset,y0+8+inset),(cx,y0+inset),(x1-7-inset,y0+8+inset),(x1-inset,y0+18+inset),(x1-inset,y1-inset)]


def fill_glass(d, box, gold=True):
    x0,y0,x1,y1=box
    ramp=AMBER if gold else CYAN
    for y in range(y0,y1+1):
        f=(y-y0)/max(1,y1-y0)
        col=ramp[2 if f<.25 else 3 if f<.65 else 4]
        line(d,[(x0,y),(x1,y)],col)
    for x,y,w,h in [(x0+3,y0+5,3,9),(x1-6,y0+18,3,12),(x0+8,y1-14,4,8)]:
        xa,ya,xb,yb=max(x0,x),max(y0,y),min(x1,x+w),min(y1,y+h)
        if xa<=xb and ya<=yb: rect(d,(xa,ya,xb,yb),ramp[5])


def amber_lancet():
    im=Image.new("RGB",(60,60),IVORY[2]); d=ImageDraw.Draw(im)
    # A stone surround rather than a flat luminous rectangle.
    d.polygon(arch_points(5,2,54,58),fill=IVORY[0])
    d.polygon(arch_points(7,3,52,56),fill=IVORY[4])
    d.polygon(arch_points(11,8,48,55),fill=BRASS[0])
    glass=Image.new("RGB",(60,60),IRON[0]); gd=ImageDraw.Draw(glass)
    fill_glass(gd,(12,10,47,54))
    mask=Image.new("L",(60,60)); ImageDraw.Draw(mask).polygon(arch_points(13,11,46,53),fill=255)
    im.paste(glass,(0,0),mask); d=ImageDraw.Draw(im)
    for x in (23,36):
        line(d,[(x,24),(x,54)],BRASS[0],2); line(d,[(x+1,26),(x+1,53)],BRASS[2])
    for y in (33,44):
        line(d,[(13,y),(46,y)],BRASS[0],2); line(d,[(13,y+1),(46,y+1)],BRASS[3])
    line(d,[(15,23),(29,34),(45,23)],BRASS[0],2)
    line(d,[(15,24),(29,35),(45,24)],BRASS[2])
    d.ellipse((26,15,33,23),fill=BRASS[0]); d.ellipse((28,17,31,21),fill=AMBER[5])
    for y in (20,39,54):
        line(d,[(5,y),(9,y)],IVORY[1]); line(d,[(50,y),(54,y)],IVORY[1])
    return im


def cockpit_glass():
    im=Image.new("RGB",(60,60),SLATE[0]); d=ImageDraw.Draw(im)
    outer=[(3,57),(3,28),(13,15),(29,2),(45,15),(56,28),(56,57)]
    d.polygon(outer,fill=IVORY[4]); d.line(outer+[outer[0]],fill=IVORY[1],width=2)
    inner=[(8,53),(8,29),(16,20),(29,8),(42,20),(51,29),(51,53)]
    d.polygon(inner,fill=BRASS[0])
    glass=Image.new("RGB",(60,60)); gd=ImageDraw.Draw(glass); fill_glass(gd,(10,10,49,51))
    mask=Image.new("L",(60,60)); ImageDraw.Draw(mask).polygon([(10,51),(10,30),(18,21),(29,11),(40,21),(49,30),(49,51)],fill=255)
    im.paste(glass,(0,0),mask); d=ImageDraw.Draw(im)
    # Curved Gothic leading, with a central vertical spine and diamond fan.
    line(d,[(29,9),(29,52)],BRASS[0],3); line(d,[(30,12),(30,52)],BRASS[3])
    line(d,[(18,22),(18,52)],BRASS[0],2); line(d,[(40,22),(40,52)],BRASS[0],2)
    line(d,[(9,32),(29,19),(50,32)],BRASS[0],2)
    line(d,[(9,32),(29,46),(50,32)],BRASS[0],2)
    line(d,[(10,44),(49,44)],BRASS[0],2)
    line(d,[(11,45),(48,45)],BRASS[2])
    for x in (4,53):
        line(d,[(x,32),(x,54)],IVORY[5])
        rivet(d,x+1,49,IVORY[0],BRASS[3])
    line(d,[(5,56),(54,56)],IVORY[5])
    return im


def fleur(d,cx,cy,color,scale=1):
    # Eight-pixel heraldic lily: a readable period motif rather than noise.
    s=scale
    d.polygon([(cx,cy-5*s),(cx-2*s,cy-2*s),(cx-1*s,cy+1*s),(cx-4*s,cy-2*s),(cx-6*s,cy-1*s),(cx-5*s,cy+2*s),(cx-2*s,cy+3*s),(cx-1*s,cy+5*s),(cx+1*s,cy+5*s),(cx+2*s,cy+3*s),(cx+5*s,cy+2*s),(cx+6*s,cy-1*s),(cx+4*s,cy-2*s),(cx+1*s,cy+1*s),(cx+2*s,cy-2*s)],fill=color)
    rect(d,(cx-3*s,cy+3*s,cx+3*s,cy+4*s),color)


def heraldry():
    im=Image.new("RGB",(60,60),RED[2]); d=ImageDraw.Draw(im)
    panel(d,(1,1,58,58),RED,2)
    # Broad ivory cross, long stem. Plating wear remains at physical edges.
    rect(d,(25,5,34,55),IVORY[4]); rect(d,(6,23,53,32),IVORY[4])
    line(d,[(25,5),(25,55)],IVORY[5]); line(d,[(6,23),(53,23)],IVORY[5])
    line(d,[(34,33),(34,55)],IVORY[2]); line(d,[(35,32),(53,32)],IVORY[2])
    for cx,cy in ((15,13),(44,13),(15,44),(44,44)):
        fleur(d,cx,cy,IVORY[4])
        rect(d,(cx,cy-4,cx,cy-2),IVORY[5])
    for x,y in [(4,4),(55,4),(4,55),(55,55)]: rivet(d,x,y,RED[0],BRASS[3])
    line(d,[(25,36),(28,36)],RED[1]); line(d,[(26,37),(28,37)],IVORY[3])
    line(d,[(49,29),(53,29)],RED[1]); line(d,[(49,30),(52,30)],IVORY[2])
    return im


def octagon(cx,cy,r):
    return [(cx-r*.42,cy-r),(cx+r*.42,cy-r),(cx+r,cy-r*.42),(cx+r,cy+r*.42),(cx+r*.42,cy+r),(cx-r*.42,cy+r),(cx-r,cy+r*.42),(cx-r,cy-r*.42)]


def engine_cyan():
    im=Image.new("RGB",(60,60),IRON[0]); d=ImageDraw.Draw(im)
    d.polygon(octagon(29.5,29.5,28),fill=BRASS[2]); d.polygon(octagon(29.5,29.5,25),fill=BRASS[4])
    d.polygon(octagon(29.5,29.5,23),fill=IRON[1]); d.polygon(octagon(29.5,29.5,19),fill=CYAN[1])
    d.polygon(octagon(29.5,29.5,16),fill=CYAN[3]); d.polygon(octagon(29.5,29.5,12),fill=CYAN[5])
    d.polygon(octagon(29.5,29.5,7),fill=CYAN[4])
    d.polygon(octagon(29.5,29.5,3),fill=CYAN[5])
    for box in [(26,2,33,12),(26,47,33,57),(2,26,12,33),(47,26,57,33)]: panel(d,box,IRON)
    for x,y in [(11,11),(48,11),(11,48),(48,48)]: rivet(d,x,y,BRASS[0],BRASS[4])
    line(d,[(18,15),(24,15)],CYAN[4]); line(d,[(15,18),(15,24)],CYAN[4])
    return im


def hull_side():
    im=ivory_brick(); d=ImageDraw.Draw(im)
    panel(d,(4,15,55,47),IVORY)
    panel(d,(7,18,52,44),IRON)
    rect(d,(10,21,48,40),IRON[0])
    for x in range(12,46,6):
        rect(d,(x,23,x+3,37),IRON[1]); line(d,[(x,23),(x+3,23)],IRON[3]); line(d,[(x,24),(x,36)],IRON[2])
    rect(d,(27,20,32,41),RED[2]); line(d,[(27,20),(32,20)],RED[4])
    for x,y in [(6,17),(53,17),(6,45),(53,45)]: rivet(d,x,y,IVORY[1],BRASS[3])
    return im


def deck():
    im=ivory_plate(); d=ImageDraw.Draw(im)
    for x in (7,49):
        panel(d,(x,5,x+4,54),BRASS)
        for y in (9,49): rivet(d,x+2,y,BRASS[0],BRASS[4])
    panel(d,(17,17,42,42),IRON)
    for y in range(21,39,4):
        line(d,[(21,y),(38,y)],IRON[0]); line(d,[(22,y+1),(38,y+1)],IRON[3])
    rect(d,(25,37,34,39),RED[2])
    return im


def engine_casing():
    im=Image.new("RGB",(60,60),IRON[1]); d=ImageDraw.Draw(im)
    for y in (0,21,43):
        panel(d,(2,y,57,min(59,y+18)),IRON)
        rect(d,(7,y+4,52,min(58,y+14)),SLATE[1])
        for x in (6,53): rivet(d,x,min(57,y+8),IRON[0],BRASS[3])
    # Brass straps and rib shadows printed here instead of small geometry.
    for x in (11,44):
        rect(d,(x-2,0,x+5,59),IRON[0]); rect(d,(x,0,x+3,59),BRASS[2]); line(d,[(x,0),(x,59)],BRASS[4]); line(d,[(x+3,0),(x+3,59)],BRASS[1])
        for y in (8,30,52): rivet(d,x+1,y,BRASS[0],BRASS[4])
    line(d,[(24,7),(34,7)],IRON[3]); line(d,[(25,8),(32,8)],SLATE[2])
    return im


def warm_window_strip():
    im=Image.new("RGB",(60,60),IVORY[2]); d=ImageDraw.Draw(im)
    for box in [(0,0,59,15),(0,44,59,59)]: panel(d,box,IVORY)
    rect(d,(1,17,58,42),IRON[0])
    for x in (6,22,38):
        panel(d,(x-2,19,x+13,40),BRASS)
        fill_glass(d,(x,22,x+10,37))
        line(d,[(x+5,22),(x+5,37)],BRASS[0]); line(d,[(x,31),(x+10,31)],BRASS[0])
        line(d,[(x,22),(x+9,22)],AMBER[5])
    for x,y in [(4,5),(55,5),(4,54),(55,54)]: rivet(d,x,y,IVORY[1],BRASS[3])
    return im


BUILDERS = [ivory_plate,ivory_brick,slate_roof,dark_iron,red_plate,brass,timber,mechanical,amber_lancet,cockpit_glass,heraldry,engine_cyan,hull_side,deck,engine_casing,warm_window_strip]


def make_atlas(output: Path, review: Path):
    output.mkdir(parents=True,exist_ok=True); review.mkdir(parents=True,exist_ok=True)
    atlas=Image.new("RGBA",(256,256),(0,0,0,0)); regions={}
    tiles=[]
    for index,(name,builder) in enumerate(zip(NAMES,BUILDERS)):
        tile=builder().convert("RGBA")
        # Alpha is packed emission, not transparency. Exact authored palette
        # membership avoids accidentally making brass/ivory surfaces glow.
        luminous = {ImageColor.getrgb(color) for color in (AMBER[2:] if index in (8,9,15) else CYAN[1:] if index == 11 else [])}
        for py in range(60):
            for px in range(60):
                rgb = tile.getpixel((px,py))[:3]
                tile.putpixel((px,py),rgb+(255 if rgb in luminous else 0,))
        tiles.append(tile)
        x=(index%4)*TILE; y=(index//4)*TILE
        atlas.paste(tile,(x+GUTTER,y+GUTTER))
        # Extruded edges protect every tile from bilinear/mipmap bleed too.
        atlas.paste(tile.crop((0,0,1,60)).resize((2,60),Image.Resampling.NEAREST),(x,y+2))
        atlas.paste(tile.crop((59,0,60,60)).resize((2,60),Image.Resampling.NEAREST),(x+62,y+2))
        atlas.paste(tile.crop((0,0,60,1)).resize((60,2),Image.Resampling.NEAREST),(x+2,y))
        atlas.paste(tile.crop((0,59,60,60)).resize((60,2),Image.Resampling.NEAREST),(x+2,y+62))
        for ox,oy,sx,sy in [(0,0,0,0),(62,0,59,0),(0,62,0,59),(62,62,59,59)]:
            atlas.paste(tile.getpixel((sx,sy)),(x+ox,y+oy,x+ox+2,y+oy+2))
        regions[name]={"index":index,"cell":[x,y,64,64],"pixels":[x+2,y+2,60,60],"uv_blender":[(x+2)/256,1-(y+62)/256,(x+62)/256,1-(y+2)/256]}
    atlas.save(output/"warden_atlas.png",optimize=True)
    manifest={"size":[256,256],"filter":"nearest","color_space":"sRGB","alpha":"packed emission mask: 0=unlit, 255=glass/engine; render as opaque","usable_tile_pixels":60,"gutter_pixels":2,"target_texels_per_metre":8,"palette":{"ivory":IVORY,"iron":IRON,"slate":SLATE,"red":RED,"brass":BRASS,"wood":WOOD,"amber":AMBER,"cyan":CYAN},"tiles":regions}
    (output/"atlas_layout.json").write_text(json.dumps(manifest,indent=2)+"\n")
    atlas.convert("RGB").resize((1024,1024),Image.Resampling.NEAREST).save(review/"warden-atlas-4x.png")
    try:
        font=ImageFont.truetype("DejaVuSans.ttf",15)
    except OSError:
        font=ImageFont.load_default()
    sheet=Image.new("RGB",(4*260,4*284),(19,25,33)); d=ImageDraw.Draw(sheet)
    for index,(name,tile) in enumerate(zip(NAMES,tiles)):
        x=(index%4)*260+10; y=(index//4)*284+8
        sheet.paste(tile.convert("RGB").resize((240,240),Image.Resampling.NEAREST),(x,y))
        d.text((x,y+247),name,font=font,fill=(223,207,173))
    sheet.save(review/"warden-atlas-contact.png")
    print(json.dumps({"atlas":str(output/"warden_atlas.png"),"layout":str(output/"atlas_layout.json"),"size":[256,256],"regions":list(regions)},indent=2))


if __name__ == "__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--output",type=Path,default=Path("assets/models/warden_blender"))
    parser.add_argument("--review",type=Path,default=Path(tempfile.gettempdir())/"lancerunner-warden-review")
    args=parser.parse_args()
    make_atlas(args.output,args.review)
