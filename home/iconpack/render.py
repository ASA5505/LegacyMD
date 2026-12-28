#!/usr/bin/env python3
"""Render LineageOS 19.1 adaptive launcher vectors for the native iOS mask."""
from pathlib import Path
import xml.etree.ElementTree as ET
import subprocess
import itertools

source = Path(__file__).parent / "source"
output = Path(__file__).resolve().parents[2] / "resources/home/lineage"
ns = "{http://schemas.android.com/apk/res/android}"
ids = itertools.count()

def attr(element, key, default=None):
    return element.get(ns + key, default)

def tag(element):
    return element.tag.split("}")[-1]

def color(value):
    if len(value) == 9 and value.startswith("#"):
        return "#" + value[3:], int(value[1:3], 16) / 255
    return value, 1

def add(element, parent, defs):
    kind = tag(element)
    if kind == "group":
        parent = ET.SubElement(parent, "g")
    if kind in ("group", "vector"):
        for child in element:
            if tag(child) == "clip-path":
                key = "clip" + str(next(ids))
                clip = ET.SubElement(defs, "clipPath", {"id": key})
                ET.SubElement(clip, "path", {"d": attr(child, "pathData")})
                parent = ET.SubElement(parent, "g", {"clip-path": f"url(#{key})"})
            else:
                add(child, parent, defs)
    elif kind == "path":
        props = {"d": attr(element, "pathData"), "fill": "none"}
        if attr(element, "fillColor"):
            props["fill"], opacity = color(attr(element, "fillColor"))
            props["fill-opacity"] = str(opacity * float(attr(element, "fillAlpha", "1")))
        if attr(element, "fillType") == "evenOdd":
            props["fill-rule"] = "evenodd"
        if attr(element, "strokeColor"):
            props["stroke"], opacity = color(attr(element, "strokeColor"))
            props["stroke-opacity"] = str(opacity)
            props["stroke-width"] = attr(element, "strokeWidth", "1")
            props["stroke-linecap"] = attr(element, "strokeLineCap", "butt")
        for child in element.iter():
            if tag(child) != "gradient":
                continue
            key = "gradient" + str(next(ids))
            gradient = ET.SubElement(defs, "radialGradient", {
                "id": key, "gradientUnits": "userSpaceOnUse",
                "cx": attr(child, "centerX"), "cy": attr(child, "centerY"),
                "r": attr(child, "gradientRadius")
            })
            for stop in child:
                fill, opacity = color(attr(stop, "color"))
                ET.SubElement(gradient, "stop", {"offset": attr(stop, "offset"), "stop-color": fill, "stop-opacity": str(opacity)})
            props["fill"] = f"url(#{key})"
            props["fill-opacity"] = attr(element, "fillAlpha", "1")
        ET.SubElement(parent, "path", props)

output.mkdir(parents=True, exist_ok=True)
for background in sorted(source.glob("*-background.xml")):
    name = background.stem.removesuffix("-background")
    foreground = source / f"{name}-foreground.xml"
    svg = ET.Element("svg", {"xmlns": "http://www.w3.org/2000/svg", "viewBox": "18 18 72 72", "width": "192", "height": "192"})
    defs = ET.SubElement(svg, "defs")
    content = ET.SubElement(svg, "g")
    for path in (background, foreground):
        add(ET.parse(path).getroot(), content, defs)
    subprocess.run(["rsvg-convert", "-o", str(output / f"{name}.png")], input=ET.tostring(svg), check=True)
