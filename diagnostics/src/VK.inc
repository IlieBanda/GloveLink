#include "vert.h"
#include "frag.h"
#define VKTRY(call) do{VkResult e=(call);if(e){[log insertString:[NSString stringWithFormat:@"Ошибка %s = %d\n",#call,e] atIndex:0];return log;}}while(0)
NSString *vulkanInfo(void){
 NSMutableString *log=[NSMutableString new];
 VkInstance i=NULL;VkDevice d=NULL;VkImage img=NULL;VkImageView view=NULL;VkDeviceMemory mem=NULL;
 VkFramebuffer fb=NULL; VkPipeline pipe=NULL;VkPipelineLayout layout=NULL;VkRenderPass rp=NULL;VkCommandPool pool=NULL;VkShaderModule mods[2]={0};
 @try {
 VkApplicationInfo ai={.sType=VK_STRUCTURE_TYPE_APPLICATION_INFO,.apiVersion=VK_API_VERSION_1_1};
 VkInstanceCreateInfo ci={.sType=VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO,.pApplicationInfo=&ai};
 VKTRY(vkCreateInstance(&ci,NULL,&i));
 uint32_t n=1;VkPhysicalDevice p;
 VKTRY(vkEnumeratePhysicalDevices(i,&n,&p));if(!n)return @"Нет Vulkan GPU";
 VkPhysicalDeviceProperties props;vkGetPhysicalDeviceProperties(p,&props);
 VkPhysicalDeviceMultiviewFeatures mv={.sType=VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_MULTIVIEW_FEATURES};
 VkPhysicalDeviceFeatures2 f={.sType=VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FEATURES_2,.pNext=&mv};
 vkGetPhysicalDeviceFeatures2(p,&f);
 [log appendFormat:@"%s · Vulkan %u.%u · max2D %u\nMultiview %u · anisotropy %u · multiDrawIndirect %u · BC %u · ASTC %u\n",props.deviceName,VK_VERSION_MAJOR(props.apiVersion),VK_VERSION_MINOR(props.apiVersion),props.limits.maxImageDimension2D,mv.multiview,f.features.samplerAnisotropy,f.features.multiDrawIndirect,f.features.textureCompressionBC,f.features.textureCompressionASTC_LDR];
 for(int j=0;j<3;j++){
 VkFormat fmt=(VkFormat[]){VK_FORMAT_R8G8B8A8_UNORM,VK_FORMAT_R16G16B16A16_SFLOAT,VK_FORMAT_D32_SFLOAT}[j];
 VkFormatProperties fp;vkGetPhysicalDeviceFormatProperties(p,fmt,&fp);
 [log appendFormat:@"%@ · attachment %d · sampling %d\n",@[@"RGBA8",@"RGBA16F",@"D32"][j],!!(fp.optimalTilingFeatures&(j==2?VK_FORMAT_FEATURE_DEPTH_STENCIL_ATTACHMENT_BIT:VK_FORMAT_FEATURE_COLOR_ATTACHMENT_BIT)),!!(fp.optimalTilingFeatures&VK_FORMAT_FEATURE_SAMPLED_IMAGE_BIT)];
 }
 VKTRY(vkEnumerateDeviceExtensionProperties(p,NULL,&n,NULL));
 NSMutableData *storage=[NSMutableData dataWithLength:n*sizeof(VkExtensionProperties)];
 VkExtensionProperties *xs=storage.mutableBytes;
 VKTRY(vkEnumerateDeviceExtensionProperties(p,NULL,&n,xs));
 NSMutableArray *names=[NSMutableArray new];
 for(int k=0;k<n;k++)[names addObject:@(xs[k].extensionName)];
 [log appendFormat:@"Device extensions (%u)\n%@",n,[names componentsJoinedByString:@"\n"]];
 const char *ext="VK_EXT_metal_objects";
 if(![names containsObject:@(ext)]){[log insertString:@"Нет VK_EXT_metal_objects\n" atIndex:0];return log;}
 float priority=1;
 VkDeviceQueueCreateInfo q={.sType=VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO,.queueCount=1,.pQueuePriorities=&priority};
 VkDeviceCreateInfo dc={.sType=VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO,.queueCreateInfoCount=1,.pQueueCreateInfos=&q,.enabledExtensionCount=1,.ppEnabledExtensionNames=&ext};
 VKTRY(vkCreateDevice(p,&dc,NULL,&d));
 VkQueue queue;vkGetDeviceQueue(d,0,0,&queue);
 VkExportMetalObjectCreateInfoEXT ex={.sType=VK_STRUCTURE_TYPE_EXPORT_METAL_OBJECT_CREATE_INFO_EXT,.exportObjectType=VK_EXPORT_METAL_OBJECT_TYPE_METAL_TEXTURE_BIT_EXT};
 VkImageCreateInfo ic={.sType=VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO,.pNext=&ex,.imageType=VK_IMAGE_TYPE_2D,.format=VK_FORMAT_R8G8B8A8_UNORM,.extent={512,256,1},.mipLevels=1,.arrayLayers=1,.samples=1,.usage=VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT|VK_IMAGE_USAGE_TRANSFER_SRC_BIT|VK_IMAGE_USAGE_SAMPLED_BIT};
 VKTRY(vkCreateImage(d,&ic,NULL,&img));
 VkMemoryRequirements req;vkGetImageMemoryRequirements(d,img,&req);
 VkMemoryAllocateInfo ma={.sType=VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,.allocationSize=req.size,.memoryTypeIndex=__builtin_ctz(req.memoryTypeBits)};
 VKTRY(vkAllocateMemory(d,&ma,NULL,&mem));VKTRY(vkBindImageMemory(d,img,mem,0));
 VkImageViewCreateInfo vc={.sType=VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO,.image=img,.viewType=VK_IMAGE_VIEW_TYPE_2D,.format=ic.format,.subresourceRange={1,0,1,0,1}};
 VKTRY(vkCreateImageView(d,&vc,NULL,&view));
 VkAttachmentDescription ad={.format=ic.format,.samples=1,.loadOp=VK_ATTACHMENT_LOAD_OP_DONT_CARE,.storeOp=VK_ATTACHMENT_STORE_OP_STORE,.stencilLoadOp=VK_ATTACHMENT_LOAD_OP_DONT_CARE,.finalLayout=VK_IMAGE_LAYOUT_GENERAL};
 VkAttachmentReference ref={0,VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL};
 VkSubpassDescription sub={.colorAttachmentCount=1,.pColorAttachments=&ref};
 VkRenderPassCreateInfo rc={.sType=VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO,.attachmentCount=1,.pAttachments=&ad,.subpassCount=1,.pSubpasses=&sub};
 VKTRY(vkCreateRenderPass(d,&rc,NULL,&rp));
 VkFramebufferCreateInfo fc={.sType=VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO,.renderPass=rp,.attachmentCount=1,.pAttachments=&view,.width=512,.height=256,.layers=1};
 VKTRY(vkCreateFramebuffer(d,&fc,NULL,&fb));
 VkPipelineShaderStageCreateInfo stages[2]={0};
 for(int j=0;j<2;j++){
 VkShaderModuleCreateInfo sc={.sType=VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO,.codeSize=j?sizeof(frag):sizeof(vert),.pCode=j?frag:vert};
 VKTRY(vkCreateShaderModule(d,&sc,NULL,&mods[j]));
 stages[j]=(VkPipelineShaderStageCreateInfo){.sType=VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO,.stage=j?VK_SHADER_STAGE_FRAGMENT_BIT:VK_SHADER_STAGE_VERTEX_BIT,.module=mods[j],.pName="main"};
 }
 VkPipelineLayoutCreateInfo lc={.sType=VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO};
 VKTRY(vkCreatePipelineLayout(d,&lc,NULL,&layout));
 VkPipelineVertexInputStateCreateInfo vi={.sType=VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO};
 VkPipelineInputAssemblyStateCreateInfo ia={.sType=VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO,.topology=VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST};
 VkViewport vp={0,0,512,256,0,1};VkRect2D rect={{0,0},{512,256}};
 VkPipelineViewportStateCreateInfo vs={.sType=VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO,.viewportCount=1,.pViewports=&vp,.scissorCount=1,.pScissors=&rect};
 VkPipelineRasterizationStateCreateInfo rs={.sType=VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO,.lineWidth=1};
 VkPipelineMultisampleStateCreateInfo ms={.sType=VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO,.rasterizationSamples=1};
 VkPipelineColorBlendAttachmentState ba={.colorWriteMask=15};
 VkPipelineColorBlendStateCreateInfo bs={.sType=VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO,.attachmentCount=1,.pAttachments=&ba};
 VkGraphicsPipelineCreateInfo pc={.sType=VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO,.stageCount=2,.pStages=stages,.pVertexInputState=&vi,.pInputAssemblyState=&ia,.pViewportState=&vs,.pRasterizationState=&rs,.pMultisampleState=&ms,.pColorBlendState=&bs,.layout=layout,.renderPass=rp};
 VKTRY(vkCreateGraphicsPipelines(d,NULL,1,&pc,NULL,&pipe));
 VkCommandPoolCreateInfo cp={.sType=VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO};
 VKTRY(vkCreateCommandPool(d,&cp,NULL,&pool));
 VkCommandBuffer cmd; VkCommandBufferAllocateInfo ca={.sType=VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO,.commandPool=pool,.commandBufferCount=1};
 VKTRY(vkAllocateCommandBuffers(d,&ca,&cmd));
 VkCommandBufferBeginInfo begin={.sType=VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO};
 VKTRY(vkBeginCommandBuffer(cmd,&begin));
 VkRenderPassBeginInfo rb={.sType=VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO,.renderPass=rp,.framebuffer=fb,.renderArea=rect};
 vkCmdBeginRenderPass(cmd,&rb,VK_SUBPASS_CONTENTS_INLINE);vkCmdBindPipeline(cmd,VK_PIPELINE_BIND_POINT_GRAPHICS,pipe);vkCmdDraw(cmd,3,1,0,0);vkCmdEndRenderPass(cmd);
 VKTRY(vkEndCommandBuffer(cmd));
 VkSubmitInfo si={.sType=VK_STRUCTURE_TYPE_SUBMIT_INFO,.commandBufferCount=1,.pCommandBuffers=&cmd};
 VKTRY(vkQueueSubmit(queue,1,&si,NULL));VKTRY(vkQueueWaitIdle(queue));
 VkExportMetalTextureInfoEXT tex={.sType=VK_STRUCTURE_TYPE_EXPORT_METAL_TEXTURE_INFO_EXT,.image=img,.plane=VK_IMAGE_ASPECT_PLANE_0_BIT};
 VkExportMetalObjectsInfoEXT obj={.sType=VK_STRUCTURE_TYPE_EXPORT_METAL_OBJECTS_INFO_EXT,.pNext=&tex};
 vkExportMetalObjectsEXT(d,&obj);
 id<MTLTexture> t=tex.mtlTexture;
 if(!t){[log insertString:@"Экспорт Metal не удался\n" atIndex:0];return log;}
 id<MTLBuffer> buf=[t.device newBufferWithLength:512*256*4 options:MTLResourceStorageModeShared];
 id<MTLCommandBuffer> cb=[[t.device newCommandQueue] commandBuffer];
 id<MTLBlitCommandEncoder> bl=[cb blitCommandEncoder];
 [bl copyFromTexture:t sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0) sourceSize:MTLSizeMake(512,256,1) toBuffer:buf destinationOffset:0 destinationBytesPerRow:2048 destinationBytesPerImage:524288];
 [bl endEncoding];[cb commit];[cb waitUntilCompleted];
 uint8_t *a=buf.contents;
 BOOL ok=a&&cb.status==MTLCommandBufferStatusCompleted&&a[0]==255&&a[2]==0&&a[2046]==255&&a[2044]==0&&a[(128*512+80)*4+1]==0&&a[(128*512+336)*4+1]==255;
 [log insertString:ok?@"PASS · Vulkan → Metal · SBS 512×256 · 2 глаза\n":@"FAIL · пиксели Metal не совпали\n" atIndex:0];return log;
 }@finally{
 if(d){vkDeviceWaitIdle(d);vkDestroyCommandPool(d,pool,NULL);vkDestroyPipeline(d,pipe,NULL);vkDestroyPipelineLayout(d,layout,NULL);for(int j=0;j<2;j++)vkDestroyShaderModule(d,mods[j],NULL);vkDestroyFramebuffer(d,fb,NULL);vkDestroyRenderPass(d,rp,NULL);vkDestroyImageView(d,view,NULL);vkDestroyImage(d,img,NULL);vkFreeMemory(d,mem,NULL);vkDestroyDevice(d,NULL);}
 if(i)vkDestroyInstance(i,NULL);
 }
}
