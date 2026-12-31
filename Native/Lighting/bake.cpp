// Embree 4 offline diffuse light transport for Ahmedabad's UV2 charts.
#include <embree4/rtcore.h>
#include <algorithm>
#include <cmath>
#include <fstream>
#include <vector>
using namespace std;
struct V {
 float x,y,z;
 V operator+(V b)const{return{x+b.x,y+b.y,z+b.z};}
 V operator-(V b)const{return{x-b.x,y-b.y,z-b.z};}
 V operator*(float b)const{return{x*b,y*b,z*b};}
};
V cross(V a,V b){return{a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};}
float dot(V a,V b){return a.x*b.x+a.y*b.y+a.z*b.z;}
V unit(V a){return a*(1.f/sqrtf(max(dot(a,a),1e-16f)));}
struct UV{float x,y;};
constexpr int W=1536,H=1792,N=W*H*3;
vector<V> p(N),n(N);
RTCScene scene;
unsigned hash32(unsigned x){
 x^=x>>16;x*=0x7feb352d;x^=x>>15;x*=0x846ca68b;return x^(x>>16);
}
V hemisphere(V normal,float r,float a){
 V t=unit(cross(normal,abs(normal.y)<.9f?V{0,1,0}:V{1,0,0}));
 return normal*sqrtf(1-r)+(t*cosf(a)+cross(normal,t)*sinf(a))*sqrtf(r);
}
float bounce(V o,V d,int depth,unsigned seed){
 RTCRayHit hit{};
 hit.ray={o.x,o.y,o.z,.004f,d.x,d.y,d.z,0,72,~0u,0,0};
 hit.hit.geomID=RTC_INVALID_GEOMETRY_ID;
 rtcIntersect1(scene,&hit);
 if(hit.hit.geomID==RTC_INVALID_GEOMETRY_ID)
  return .055f+.31f*max(0.f,d.y);
 V normal=unit({hit.hit.Ng_x,hit.hit.Ng_y,hit.hit.Ng_z});
 if(dot(d,normal)>0) normal=normal*(-1);
 V q=o+d*hit.ray.tfar+normal*.004f;
 V sun=unit({.29f,.87f,.40f});
 float direct=max(0.f,dot(sun,normal));
 if(direct>0){
  RTCRay ray={q.x,q.y,q.z,.003f,sun.x,sun.y,sun.z,0,120,~0u,0,0};
  rtcOccluded1(scene,&ray);
  if(ray.tfar<0) direct=0;
 }
 float ambient=.055f;
 if(depth==0)ambient=bounce(q,hemisphere(normal,float(seed&65535)/65536,(seed>>16)*.000095874f),1,seed);
 return .37f*(ambient+.56f*direct);
}
int main(){
 RTCDevice device=rtcNewDevice(nullptr);
 scene=rtcNewScene(device);
 ifstream in("mesh.bin",ios::binary);
 int count,total,height,offset;
 while(in.read((char*)&count,4)){
  in.read((char*)&total,4);in.read((char*)&height,4);in.read((char*)&offset,4);
  RTCGeometry g=rtcNewGeometry(device,RTC_GEOMETRY_TYPE_TRIANGLE);
  V* v=(V*)rtcSetNewGeometryBuffer(g,RTC_BUFFER_TYPE_VERTEX,0,RTC_FORMAT_FLOAT3,12,count);
  int* ix=(int*)rtcSetNewGeometryBuffer(g,RTC_BUFFER_TYPE_INDEX,0,RTC_FORMAT_UINT3,12,total/3);
  vector<V> normals(count);vector<UV> uv(count);
  in.read((char*)v,12*count);in.read((char*)normals.data(),12*count);
  in.read((char*)uv.data(),8*count);in.read((char*)ix,4*total);
  for(auto &u:uv){u.x=roundf(u.x*W);u.y=roundf(u.y*height)+offset;}
  for(int j=0;j<total;j+=3){
   int a=ix[j],b=ix[j+1],c=ix[j+2];
   UV A=uv[a],B=uv[b],C=uv[c];
   float dx=B.x-A.x,dy=B.y-A.y,ex=C.x-A.x,ey=C.y-A.y;
   float det=dx*ey-dy*ex;
   if(abs(det)<.01) continue;
   for(int y=min({A.y,B.y,C.y});y<max({A.y,B.y,C.y});++y)
    for(int x=min({A.x,B.x,C.x});x<max({A.x,B.x,C.x});++x){
     float u=((x+.5f-A.x)*ey-(y+.5f-A.y)*ex)/det;
     float w=((y+.5f-A.y)*dx-(x+.5f-A.x)*dy)/det;
     if(u<0||w<0||u+w>1.00001f) continue;
     p[y*W+x]=v[a]*(1-u-w)+v[b]*u+v[c]*w;
     n[y*W+x]=normals[a];
    }
  }
  rtcCommitGeometry(g);rtcAttachGeometry(scene,g);rtcReleaseGeometry(g);
 }
 rtcCommitScene(scene);
 vector<float> light(N);
 #pragma omp parallel for schedule(dynamic,512)
 for(int i=0;i<N;++i){
  if(dot(n[i],n[i])<.5f)continue;
  float rotation=(hash32(i)&65535)*.000095874f;
  for(int s=0;s<32;s++)
   light[i]+=bounce(p[i]+n[i]*.004f,hemisphere(n[i],(s+.5f)/32,rotation+2.399963f*s),0,hash32(i*32+s))/32;
 }
 // Keep lateral filtering within each chart, then extend the edges into padding.
 for(int pass=0;pass<3;pass++){
  auto src=light;
  for(int i=0;i<N;i++){
   if((pass==0)!=(src[i]>0))continue;
   float sum=0;int weight=0;
   for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){
    int j=i+y*W+x;
    if(j<0||j>=N||abs(i%W-j%W)>1||j/(W*H)!=i/(W*H)||src[j]==0)continue;
    int k=(x==0?2:1)*(y==0?2:1);
    weight+=k;sum+=k*src[j];
   }
   if(weight)light[i]=sum/weight;
  }
 }
 for(int layer=0;layer<3;layer++){
  ofstream out("layer"+to_string(layer)+".rgb",ios::binary);
  for(int i=layer*W*H;i<(layer+1)*W*H;i++)
   for(float tint:{.91f,.96f,1.f})out.put((unsigned char)clamp(light[i]*255*tint+.5f,0.f,255.f));
 }
 rtcReleaseScene(scene);rtcReleaseDevice(device);
}
