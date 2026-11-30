// Usage: d3d11_probe.exe <shader.cso>...
// Creates WARP devices limited to feature level 10_1 and 11_0 and reports the
// HRESULTs of creating each shader and a structured buffer + SRV like the one
// ANGLE binds for a StructuredBuffer uniform block.
#include <d3d11.h>
#include <cstdio>
#include <fstream>
#include <iterator>
#include <string>
#include <vector>
#pragma comment(lib, "d3d11.lib")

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

int main(int argc, char **argv) {
    D3D_FEATURE_LEVEL levels[] = {D3D_FEATURE_LEVEL_10_1, D3D_FEATURE_LEVEL_11_0};
    const char *names[] = {"10_1", "11_0"};
    for (int l = 0; l < 2; ++l) {
        ID3D11Device *dev = nullptr;
        ID3D11DeviceContext *ctx = nullptr;
        D3D_FEATURE_LEVEL got;
        bool debug = true;
        HRESULT hr = D3D11CreateDevice(nullptr, D3D_DRIVER_TYPE_WARP, nullptr, D3D11_CREATE_DEVICE_DEBUG,
                                       &levels[l], 1, D3D11_SDK_VERSION, &dev, &got, &ctx);
        if (FAILED(hr)) {
            debug = false;
            hr = D3D11CreateDevice(nullptr, D3D_DRIVER_TYPE_WARP, nullptr, 0, &levels[l], 1,
                                   D3D11_SDK_VERSION, &dev, &got, &ctx);
        }
        printf("== WARP requested FL %s: hr=0x%08lx got=0x%x debug_layer=%d\n", names[l], hr, got, debug);
        if (FAILED(hr)) continue;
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
