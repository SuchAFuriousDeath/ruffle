"""Fill the link-time placeholders that ANGLE leaves in WEBGL_debug_shaders output.

Usage: python fill_angle_hlsl.py <in.hlsl> <out.hlsl>

ANGLE's D3D backend generates the VS_INPUT / VS_OUTPUT / PS_OUTPUT structs and
their glue at link time. This script writes a minimal stand-in for that glue,
derived from the static attribute/varying/output declarations in the file, so
that the rest of the translated HLSL (including the uniform block
declarations) can be compiled with fxc unchanged.
"""
import re
import sys

src = open(sys.argv[1], encoding="utf-8").read()
is_vertex = "@@ VERTEX ATTRIBUTES @@" in src

decl = re.compile(r"^static\s+((?:linear|nointerpolation|centroid|noperspective|sample)\s+)*(\w+)\s+(\w+)\s*=", re.M)


def section(name):
    start = src.find(f"// {name}\n")
    if start < 0:
        return []
    end = src.find("\n\n", start + len(name) + 4)
    while end >= 0 and src[end + 2:].startswith("static"):
        end = src.find("\n\n", end + 2)
    body = src[start:end if end >= 0 else None]
    return [(m.group(1) or "", m.group(2), m.group(3)) for m in decl.finditer(body)]


varyings = [v for v in section("Varyings") if not v[2].startswith(("out_", "gl_"))]

if is_vertex:
    attrs = [a for a in section("Attributes") if not a[2].startswith("gl_")]
    vin = "struct VS_INPUT {\n"
    vin += "".join(f"    {t} {n} : TEXCOORD{i};\n" for i, (_, t, n) in enumerate(attrs))
    vin += "    uint harness_instance_id : SV_InstanceID;\n};\n"
    vin += "void initAttributes(VS_INPUT input) {\n"
    vin += "".join(f"    {n} = input.{n};\n" for _, t, n in attrs)
    vin += "    gl_InstanceID = int(input.harness_instance_id);\n}\n"
    vout = "struct VS_OUTPUT {\n    float4 gl_Position : SV_Position;\n"
    vout += "".join(f"    {q}{t} {n} : TEXCOORD{i};\n" for i, (q, t, n) in enumerate(varyings))
    vout += "};\nVS_OUTPUT generateOutput(VS_INPUT input) {\n    VS_OUTPUT o;\n    o.gl_Position = gl_Position;\n"
    vout += "".join(f"    o.{n} = {n};\n" for _, t, n in varyings)
    vout += "    return o;\n}\n"
    src = src.replace("@@ VERTEX ATTRIBUTES @@", vin)
    src = src.replace("@@ VERTEX OUTPUT @@", vout)
    src = src.replace("@@ MAIN PROLOGUE @@", "initAttributes(input);")
else:
    outs = [o for o in re.findall(r"^static\s+(\w+)\s+(out_\w+)\s*=", src, re.M)]
    pout = "struct PS_OUTPUT {\n"
    pout += "".join(f"    {t} {n} : SV_Target{i};\n" for i, (t, n) in enumerate(outs))
    pout += "};\nPS_OUTPUT generateOutput() {\n    PS_OUTPUT o;\n"
    pout += "".join(f"    o.{n} = {n};\n" for t, n in outs)
    pout += "    return o;\n}\n"
    params = ["float4 harness_position : SV_Position"]
    params += [f"{q}{t} harness_{n} : TEXCOORD{i}" for i, (q, t, n) in enumerate(varyings)]
    prologue = "gl_FragCoord = harness_position;\n" if "gl_FragCoord" in src else ""
    prologue += "".join(f"{n} = harness_{n};\n" for _, t, n in varyings)
    src = src.replace("@@ PIXEL OUTPUT @@", pout)
    src = src.replace("@@ PIXEL MAIN PARAMETERS @@", ", ".join(params))
    src = src.replace("@@ MAIN PROLOGUE @@", prologue)

open(sys.argv[2], "w", encoding="utf-8").write(src)
