package graphics

import D3D12 "vendor:directx/d3d12"

allocateSRV::proc(allocator: ^SRVAllocator, cpu: ^D3D12.CPU_DESCRIPTOR_HANDLE, gpu: ^D3D12.GPU_DESCRIPTOR_HANDLE){
    allocator.heap->GetCPUDescriptorHandleForHeapStart(cpu)
    allocator.heap->GetGPUDescriptorHandleForHeapStart(gpu)

	descriptor_index: u32
	if len(allocator.free_descriptors) > 0{
		descriptor_index = allocator.free_descriptors[len(allocator.free_descriptors)-1]
		pop(&allocator.free_descriptors)
	} else{
		assert(allocator.next_descriptor < allocator.capacity, "DX12 SRV descriptor heap is full")
		descriptor_index = allocator.next_descriptor
		allocator.next_descriptor += 1
	}
	offset := u64(descriptor_index) * u64(allocator.descriptor_size)

    cpu.ptr += D3D12.SIZE_T(offset)
    gpu.ptr += offset
}

releaseTexture::proc(allocator: ^SRVAllocator, texture: ^Texture){
	if texture.resource != nil{
		texture.resource->Release()
		append(&allocator.free_descriptors, texture.srv_descriptor_index)
	}
	texture^ = {}
}
