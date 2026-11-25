package assets

import D3D11 "vendor:directx/d3d11"
import DXGI "vendor:directx/dxgi"
import imgs "../images"
import "core:strings"

Image_Asset::struct{
    name:    string,
    texture: ^D3D11.ITexture2D,
    srv:     ^D3D11.IShaderResourceView,
    width:   u32,
    height:  u32,
}

Manager::struct{
    device:  ^D3D11.IDevice,
    images:  [dynamic]Image_Asset,
}

init::proc(device: ^D3D11.IDevice) -> Manager{
    return Manager{device = device}
}

load_png::proc(manager: ^Manager, resource_name: string){
    for asset in manager.images {
        if asset.name == resource_name {
            return
        }
    }

    decoded := imgs.load_image_png(resource_name)
    defer imgs.destroy_image_data(&decoded)

    desc := D3D11.TEXTURE2D_DESC{
        Width      = u32(decoded.width),
        Height     = u32(decoded.height),
        MipLevels  = 1,
        ArraySize  = 1,
        Format     = DXGI.FORMAT.R8G8B8A8_UNORM,
        SampleDesc = {Count = 1, Quality = 0},
        Usage      = .DEFAULT,
        BindFlags  = {.SHADER_RESOURCE},
    }
    initial_data := D3D11.SUBRESOURCE_DATA{
        pSysMem     = raw_data(decoded.pixels),
        SysMemPitch = u32(decoded.width * 4),
    }

    texture: ^D3D11.ITexture2D
    hr := manager.device->CreateTexture2D(&desc, &initial_data, &texture)
    assert(hr >= 0, "Failed to create image texture")

    srv_desc := D3D11.SHADER_RESOURCE_VIEW_DESC{
        Format        = DXGI.FORMAT.R8G8B8A8_UNORM,
        ViewDimension = .TEXTURE2D,
        Texture2D     = {MostDetailedMip = 0, MipLevels = 1},
    }
    srv: ^D3D11.IShaderResourceView
    resource := transmute(^D3D11.IResource)texture
    hr = manager.device->CreateShaderResourceView(resource, &srv_desc, &srv)
    assert(hr >= 0, "Failed to create image shader resource view")

    name_copy, err := strings.clone(resource_name)
    assert(err == nil, "Failed to store image resource name")

    append(&manager.images, Image_Asset{
        name = name_copy,
        texture = texture,
        srv = srv,
        width = u32(decoded.width),
        height = u32(decoded.height),
    })
}

get_srv::proc(manager: ^Manager, resource_name: string) -> ^D3D11.IShaderResourceView{
    index := find_image_index(manager, resource_name)
    return manager.images[index].srv
}

get_dimensions::proc(manager: ^Manager, resource_name: string) -> (width, height: u32){
    index := find_image_index(manager, resource_name)
    asset := manager.images[index]
    return asset.width, asset.height
}

find_image_index::proc(manager: ^Manager, resource_name: string) -> int{
    for index in 0..<len(manager.images) {
        if manager.images[index].name == resource_name {
            return index
        }
    }
    panic("Image is not loaded in the asset manager")
}

destroy::proc(manager: ^Manager){
    for &asset in manager.images {
        if asset.srv != nil {
            asset.srv->Release()
        }
        if asset.texture != nil {
            asset.texture->Release()
        }
        delete(asset.name)
    }
    delete(manager.images)
    manager^ = {}
}
