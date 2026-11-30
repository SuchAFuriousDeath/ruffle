// Usage: d3d11_probe.exe <shader.cso>...
// Creates WARP devices limited to feature level 10_1 and 11_0 and reports the
// HRESULTs of creating each shader and a structured buffer + SRV like the one
// ANGLE binds for a StructuredBuffer uniform block.
#include <d3d11.h>
#include <dxgi.h>
#include <cstdio>
#include <fstream>
#include <iterator>
#include <string>
#include <vector>
#pragma comment(lib, "d3d11.lib")
#include <cstdlib>

static D3D_DRIVER_TYPE g_driver = D3D_DRIVER_TYPE_WARP;
static const char *g_driverName = "WARP";

static void pickDriver() {
    const char *d = getenv("PROBE_DRIVER");
    if (d && std::string(d) == "ref") {
        g_driver = D3D_DRIVER_TYPE_REFERENCE;
        g_driverName = "REFERENCE";
    }
}

static void printAdapter(ID3D11Device *dev) {
    IDXGIDevice *dxgi = nullptr;
    if (FAILED(dev->QueryInterface(__uuidof(IDXGIDevice), (void **)&dxgi))) {
        printf("  adapter: (no IDXGIDevice)\n");
        return;
    }
    IDXGIAdapter *ad = nullptr;
    DXGI_ADAPTER_DESC d = {};
    if (SUCCEEDED(dxgi->GetAdapter(&ad)) && SUCCEEDED(ad->GetDesc(&d))) {
        printf("  adapter: \"%ls\" vendor=0x%04x device=0x%04x\n", d.Description, d.VendorId, d.DeviceId);
    }
    if (ad) ad->Release();
    dxgi->Release();
    printf("  loaded: d3d11ref.dll=%d d3d10warp.dll=%d\n", GetModuleHandleA("d3d11ref.dll") != nullptr,
           GetModuleHandleA("d3d10warp.dll") != nullptr);
}

static void dumpMessages(ID3D11Device *dev) {
    ID3D11InfoQueue *q = nullptr;
    if (FAILED(dev->QueryInterface(__uuidof(ID3D11InfoQueue), (void **)&q))) return;
    for (UINT64 i = 0; i < q->GetNumStoredMessages(); ++i) {
        SIZE_T len = 0;
        q->GetMessage(i, nullptr, &len);
        std::vector<char> buf(len);
        auto *m = (D3D11_MESSAGE *)buf.data();
        q->GetMessage(i, m, &len);
        printf("    debug: %.*s\n", (int)m->DescriptionByteLength, m->pDescription);
    }
    q->ClearStoredMessages();
    q->Release();
}

static std::vector<char> readFile(const char *p) {
    std::ifstream f(p, std::ios::binary);
    return std::vector<char>((std::istreambuf_iterator<char>(f)), {});
}

// Draws one instanced triangle with color.vert/color.frag bytecode, binding
// either a structured-buffer SRV at VS t0 (master) or a constant buffer at
// VS b3 (fix), and reports debug-layer messages and the device state.
static int drawTest(const char *vsPath, const char *psPath, bool structured) {
    D3D_FEATURE_LEVEL levels[] = {D3D_FEATURE_LEVEL_10_0, D3D_FEATURE_LEVEL_10_1, D3D_FEATURE_LEVEL_11_0};
    const char *names[] = {"10_0", "10_1", "11_0"};
    auto vsCode = readFile(vsPath), psCode = readFile(psPath);
    for (int l = 0; l < 3; ++l) {
        ID3D11Device *dev = nullptr;
        ID3D11DeviceContext *ctx = nullptr;
        D3D_FEATURE_LEVEL got;
        HRESULT hr = D3D11CreateDevice(nullptr, g_driver, nullptr, D3D11_CREATE_DEVICE_DEBUG,
                                       &levels[l], 1, D3D11_SDK_VERSION, &dev, &got, &ctx);
        printf("== draw %s / %s structured=%d on %s FL %s: hr=0x%08lx got=0x%x\n", vsPath, psPath, structured, g_driverName, names[l], hr, got);
        if (FAILED(hr)) continue;
        printAdapter(dev);
        ID3D11VertexShader *vs = nullptr;
        ID3D11PixelShader *ps = nullptr;
        printf("  CreateVertexShader hr=0x%08lx\n", dev->CreateVertexShader(vsCode.data(), vsCode.size(), nullptr, &vs));
        printf("  CreatePixelShader hr=0x%08lx\n", dev->CreatePixelShader(psCode.data(), psCode.size(), nullptr, &ps));
        D3D11_INPUT_ELEMENT_DESC ie[] = {
            {"TEXCOORD", 0, DXGI_FORMAT_R32G32_FLOAT, 0, 0, D3D11_INPUT_PER_VERTEX_DATA, 0},
            {"TEXCOORD", 1, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, 8, D3D11_INPUT_PER_VERTEX_DATA, 0},
        };
        ID3D11InputLayout *il = nullptr;
        printf("  CreateInputLayout hr=0x%08lx\n", dev->CreateInputLayout(ie, 2, vsCode.data(), vsCode.size(), &il));
        dumpMessages(dev);

        float verts[3][6] = {{0, 0, 1, 1, 1, 1}, {1, 0, 1, 1, 1, 1}, {0, 1, 1, 1, 1, 1}};
        D3D11_BUFFER_DESC vbd = {sizeof(verts), D3D11_USAGE_DEFAULT, D3D11_BIND_VERTEX_BUFFER, 0, 0, 0};
        D3D11_SUBRESOURCE_DATA vinit = {verts};
        ID3D11Buffer *vb = nullptr;
        dev->CreateBuffer(&vbd, &vinit, &vb);

        // Identity matrices for globals and every transform, white mult color.
        std::vector<float> data(96 / 4 * 512, 0.0f);
        for (int i = 0; i < 512; ++i) {
            float *t = &data[i * 24];
            t[0] = t[5] = t[10] = t[15] = 1;
            for (int k = 16; k < 20; ++k) t[k] = 1;
        }
        // Globals (element 0 of b2): map z = 0 to depth 0 after ANGLE's z * 2 - w.
        data[11] = data[14] = 0.5f;
        D3D11_SUBRESOURCE_DATA init = {data.data()};
        D3D11_BUFFER_DESC cbd = {96 * 512, D3D11_USAGE_DEFAULT, D3D11_BIND_CONSTANT_BUFFER, 0, 0, 0};
        ID3D11Buffer *cbs[4] = {};
        for (auto &cb : cbs) dev->CreateBuffer(&cbd, &init, &cb);
        ctx->VSSetConstantBuffers(0, 4, cbs);
        ctx->PSSetConstantBuffers(0, 4, cbs);
        if (structured) {
            D3D11_BUFFER_DESC sbd = {96 * 512, D3D11_USAGE_DEFAULT, D3D11_BIND_SHADER_RESOURCE, 0,
                                     D3D11_RESOURCE_MISC_BUFFER_STRUCTURED, 96};
            ID3D11Buffer *sb = nullptr;
            printf("  CreateBuffer(structured) hr=0x%08lx\n", dev->CreateBuffer(&sbd, &init, &sb));
            D3D11_SHADER_RESOURCE_VIEW_DESC sd = {};
            sd.Format = DXGI_FORMAT_UNKNOWN;
            sd.ViewDimension = D3D11_SRV_DIMENSION_BUFFER;
            sd.Buffer.NumElements = 512;
            ID3D11ShaderResourceView *srv = nullptr;
            printf("  CreateShaderResourceView hr=0x%08lx\n", dev->CreateShaderResourceView(sb, &sd, &srv));
            ctx->VSSetShaderResources(0, 1, &srv);
            dumpMessages(dev);
        }

        D3D11_TEXTURE2D_DESC td = {16, 16, 1, 1, DXGI_FORMAT_R8G8B8A8_UNORM, {1, 0}, D3D11_USAGE_DEFAULT, D3D11_BIND_RENDER_TARGET, 0, 0};
        ID3D11Texture2D *rt = nullptr;
        dev->CreateTexture2D(&td, nullptr, &rt);
        ID3D11RenderTargetView *rtv = nullptr;
        dev->CreateRenderTargetView(rt, nullptr, &rtv);
        float clear[4] = {0, 0, 0, 0};
        ctx->ClearRenderTargetView(rtv, clear);
        ctx->OMSetRenderTargets(1, &rtv, nullptr);
        D3D11_VIEWPORT vp = {0, 0, 16, 16, 0, 1};
        ctx->RSSetViewports(1, &vp);
        D3D11_RASTERIZER_DESC rd = {D3D11_FILL_SOLID, D3D11_CULL_NONE, FALSE, 0, 0, 0, FALSE, FALSE, FALSE, FALSE};
        ID3D11RasterizerState *rs = nullptr;
        dev->CreateRasterizerState(&rd, &rs);
        ctx->RSSetState(rs);
        UINT stride = 24, off = 0;
        ctx->IASetVertexBuffers(0, 1, &vb, &stride, &off);
        ctx->IASetInputLayout(il);
        ctx->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
        ctx->VSSetShader(vs, nullptr, 0);
        ctx->PSSetShader(ps, nullptr, 0);
        ctx->DrawInstanced(3, 1, 0, 0);

        td.Usage = D3D11_USAGE_STAGING;
        td.BindFlags = 0;
        td.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
        ID3D11Texture2D *st = nullptr;
        dev->CreateTexture2D(&td, nullptr, &st);
        ctx->CopyResource(st, rt);
        D3D11_MAPPED_SUBRESOURCE m = {};
        hr = ctx->Map(st, 0, D3D11_MAP_READ, 0, &m);
        int lit = 0;
        if (SUCCEEDED(hr)) {
            for (int y = 0; y < 16; ++y)
                for (int x = 0; x < 16; ++x)
                    if (((unsigned char *)m.pData)[y * m.RowPitch + x * 4 + 3]) ++lit;
            ctx->Unmap(st, 0);
        }
        printf("  Draw done: map hr=0x%08lx, pixels with alpha>0: %d/256, removed reason=0x%08lx\n", hr, lit, dev->GetDeviceRemovedReason());
        dumpMessages(dev);
    }
    return 0;
}

int main(int argc, char **argv) {
    pickDriver();
    if (argc == 5 && std::string(argv[1]) == "draw") return drawTest(argv[2], argv[3], argv[4][0] == '1');
    if (argc == 2 && std::string(argv[1]) == "maxfl") {
        // Default adapter, all feature levels: what an app like ANGLE would get.
        D3D_FEATURE_LEVEL all[] = {D3D_FEATURE_LEVEL_11_1, D3D_FEATURE_LEVEL_11_0, D3D_FEATURE_LEVEL_10_1, D3D_FEATURE_LEVEL_10_0};
        ID3D11Device *dev = nullptr;
        D3D_FEATURE_LEVEL got = (D3D_FEATURE_LEVEL)0;
        HRESULT hr = D3D11CreateDevice(nullptr, D3D_DRIVER_TYPE_HARDWARE, nullptr, 0, all, 4, D3D11_SDK_VERSION, &dev, &got, nullptr);
        printf("== maxfl HARDWARE: hr=0x%08lx got=0x%x\n", hr, got);
        if (dev) printAdapter(dev);
        return 0;
    }
    D3D_FEATURE_LEVEL levels[] = {D3D_FEATURE_LEVEL_10_0, D3D_FEATURE_LEVEL_10_1, D3D_FEATURE_LEVEL_11_0};
    const char *names[] = {"10_0", "10_1", "11_0"};
    for (int l = 0; l < 3; ++l) {
        ID3D11Device *dev = nullptr;
        ID3D11DeviceContext *ctx = nullptr;
        D3D_FEATURE_LEVEL got;
        bool debug = true;
        HRESULT hr = D3D11CreateDevice(nullptr, g_driver, nullptr, D3D11_CREATE_DEVICE_DEBUG,
                                       &levels[l], 1, D3D11_SDK_VERSION, &dev, &got, &ctx);
        if (FAILED(hr)) {
            debug = false;
            hr = D3D11CreateDevice(nullptr, g_driver, nullptr, 0, &levels[l], 1,
                                   D3D11_SDK_VERSION, &dev, &got, &ctx);
        }
        printf("== %s requested FL %s: hr=0x%08lx got=0x%x debug_layer=%d\n", g_driverName, names[l], hr, got, debug);
        if (FAILED(hr)) continue;
        printAdapter(dev);
        D3D11_FEATURE_DATA_D3D10_X_HARDWARE_OPTIONS opt = {};
        dev->CheckFeatureSupport(D3D11_FEATURE_D3D10_X_HARDWARE_OPTIONS, &opt, sizeof(opt));
        printf("  ComputeShaders_Plus_RawAndStructuredBuffers_Via_Shader_4_x=%d\n",
               opt.ComputeShaders_Plus_RawAndStructuredBuffers_Via_Shader_4_x);

        D3D11_BUFFER_DESC bd = {};
        bd.ByteWidth = 96 * 512;
        bd.Usage = D3D11_USAGE_DEFAULT;
        bd.BindFlags = D3D11_BIND_SHADER_RESOURCE;
        bd.MiscFlags = D3D11_RESOURCE_MISC_BUFFER_STRUCTURED;
        bd.StructureByteStride = 96;
        ID3D11Buffer *sb = nullptr;
        hr = dev->CreateBuffer(&bd, nullptr, &sb);
        printf("  CreateBuffer(structured, stride 96, 512 elems): hr=0x%08lx\n", hr);
        dumpMessages(dev);
        if (sb) {
            D3D11_SHADER_RESOURCE_VIEW_DESC sd = {};
            sd.Format = DXGI_FORMAT_UNKNOWN;
            sd.ViewDimension = D3D11_SRV_DIMENSION_BUFFER;
            sd.Buffer.NumElements = 512;
            ID3D11ShaderResourceView *srv = nullptr;
            hr = dev->CreateShaderResourceView(sb, &sd, &srv);
            printf("  CreateShaderResourceView(structured): hr=0x%08lx\n", hr);
            dumpMessages(dev);
        }
        D3D11_BUFFER_DESC cd = {};
        cd.ByteWidth = 96 * 512;
        cd.Usage = D3D11_USAGE_DEFAULT;
        cd.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
        ID3D11Buffer *cb = nullptr;
        hr = dev->CreateBuffer(&cd, nullptr, &cb);
        printf("  CreateBuffer(constant, %u bytes): hr=0x%08lx\n", cd.ByteWidth, hr);
        dumpMessages(dev);

        for (int i = 1; i < argc; ++i) {
            std::ifstream f(argv[i], std::ios::binary);
            std::vector<char> code((std::istreambuf_iterator<char>(f)), {});
            std::string p = argv[i];
            if (p.find(".vert.") != std::string::npos) {
                ID3D11VertexShader *vs = nullptr;
                hr = dev->CreateVertexShader(code.data(), code.size(), nullptr, &vs);
            } else {
                ID3D11PixelShader *ps = nullptr;
                hr = dev->CreatePixelShader(code.data(), code.size(), nullptr, &ps);
            }
            printf("  Create shader %s (%zu bytes): hr=0x%08lx\n", argv[i], code.size(), hr);
            dumpMessages(dev);
        }
    }
    return 0;
}
