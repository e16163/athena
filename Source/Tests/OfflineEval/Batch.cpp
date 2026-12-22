// Developer-only Qwen3-VL-2B text evaluation, fixed geometry and trusted local weights.
#include <Accelerate/Accelerate.h>
#include <arm_neon.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <iostream>
#include <map>
#include <vector>
#include <cmath>
#include <algorithm>
using namespace std;
map<string,unsigned char*> dataMap;
float bf(const unsigned short *p){return __builtin_bit_cast(float,unsigned(*p)<<16);}
struct Matrix {unsigned char *wt; unsigned short *st,*bt; Matrix(string n):wt(dataMap.at(n+".weight")),st((unsigned short*)dataMap.at(n+".scales")),bt((unsigned short*)dataMap.at(n+".biases")){}
void unpack(int row,int size,float *out){
 int start=row*size/64;
 auto w=wt+start*32;
 auto s=st+start;
 auto b=bt+start;
 for(int i=0;i<size/64;i++){
  auto sc=vdupq_n_f32(bf(s+i)),bi=vdupq_n_f32(bf(b+i));
  for(int j=0;j<4;j++,w+=8){
   auto z=vld1_u8(w);auto a=vzip_u8(vand_u8(z,vdup_n_u8(15)),vshr_n_u8(z,4));
   for(int t=0;t<2;t++){
    auto u=vmovl_u8(a.val[t]);
    vst1q_f32(out,vfmaq_f32(bi,sc,vcvtq_f32_u32(vmovl_u16(vget_low_u16(u)))));
    vst1q_f32(out+4,vfmaq_f32(bi,sc,vcvtq_f32_u32(vmovl_high_u16(u))));out+=8;
   }
  }
 }
}
};
using V=vector<float>;
V norm(string n,V x,int size=2048){
 auto p=(unsigned short*)dataMap.at(n+".weight");
 for(int j=0;j<x.size();j+=size){
  float f;vDSP_svesq(x.data()+j,1,&f,size);f=1/sqrtf(f/size+1e-6f);
  for(int i=0;i<size;i++)x[j+i]*=f*bf(p+i);
 }
 return x;
}
void rope(V &x,int step){
 for(int i=0;i<64;i++){
  float t=step*powf(5000000,-i/64.f),c=cosf(t),s=sinf(t);
  for(int j=i;j<x.size();j+=128){float a=x[j],b=x[j+64];x[j]=a*c-b*s;x[j+64]=a*s+b*c;}
 }
}
// Each prompt has its own ancestry. Share identical prefixes, never attention across siblings.
struct Node { int token,parent,depth; };
vector<Node> nodes;
vector<V> keys[28],values[28];
V linear(string n,const V&x,int input,int output){
 Matrix m(n);
 int count=x.size()/input;
 V y(count*output);
 constexpr int block=384;
 V weights(input*block);
 for(int start=0;start<output;start+=block){
  int size=min(block,output-start);
  for(int j=0;j<size;j++)m.unpack(start+j,input,weights.data()+j*input);
  cblas_sgemm(CblasRowMajor,CblasNoTrans,CblasTrans,count,size,input,1,x.data(),input,weights.data(),input,0,y.data()+start,output);
 }
 return y;
}
V slice(const V&x,int i,int dim){return V(x.begin()+i*dim,x.begin()+(i+1)*dim);}
void residual(V&x,const V&z){for(size_t i=0;i<x.size();i++)x[i]+=z[i];}
V forward(int first,int end){
 string root="language_model.model.",em=root+"embed_tokens";
 V x((end-first)*2048);Matrix embedding(em);
 for(int i=first;i<end;i++)embedding.unpack(nodes[i].token,2048,x.data()+(i-first)*2048);
 for(int l=0;l<28;l++){
  string p=root+"layers."+to_string(l)+".",a=p+"self_attn.",m=p+"mlp.";
  auto r=norm(p+"input_layernorm",x);
  auto Q=norm(a+"q_norm",linear(a+"q_proj",r,2048,2048),128);
  auto K=norm(a+"k_norm",linear(a+"k_proj",r,2048,1024),128);
  auto vals=linear(a+"v_proj",r,2048,1024);
  V y(x.size());
  for(int i=first;i<end;i++){
   int j=i-first;
   V q=slice(Q,j,2048),k=slice(K,j,1024);
   rope(q,nodes[i].depth);rope(k,nodes[i].depth);
   keys[l].push_back(std::move(k));values[l].push_back(slice(vals,j,1024));
   vector<int> path;
   for(int z=i;z>=0;z=nodes[z].parent)path.push_back(z);
   for(int h=0;h<16;h++){
    int off=128*(h/2);V prob(path.size());
    for(int z=0;z<path.size();z++){
     vDSP_dotpr(q.data()+128*h,1,keys[l][path[z]].data()+off,1,&prob[z],128);
     prob[z]/=sqrtf(128);
    }
    float mx=*max_element(prob.begin(),prob.end()),sum=0;
    for(auto &f:prob){f=expf(f-mx);sum+=f;}
    for(int z=0;z<path.size();z++){
     float f=prob[z]/sum;
     const float *v=values[l][path[z]].data()+off;
     float *dst=y.data()+j*2048+128*h;
     vDSP_vsma(v,1,&f,dst,1,dst,1,128);
    }
   }
  }
  residual(x,linear(a+"o_proj",y,2048,2048));
  r=norm(p+"post_attention_layernorm",x);
  auto g=linear(m+"gate_proj",r,2048,6144),u=linear(m+"up_proj",r,2048,6144);
  int count=g.size();V neg(count);
  vDSP_vneg(g.data(),1,neg.data(),1,count);vvexpf(neg.data(),neg.data(),&count);
  for(int i=0;i<count;i++)g[i]=g[i]*u[i]/(1+neg[i]);
  residual(x,linear(m+"down_proj",g,6144,2048));
 }
 return norm(root+"norm",x);
}
int main(){
 const float penalty=getenv("PENALTY")?stof(getenv("PENALTY")):1.08f;
 vector<int> seen(151936);int epoch=0;
 int fd=open("TutorModel/model.safetensors",O_RDONLY);struct stat st;
 if(fd<0||fstat(fd,&st)||st.st_size!=1782040921)return 2;
 auto addr=(unsigned char*)mmap(nullptr,st.st_size,PROT_READ,MAP_PRIVATE,fd,0);
 if(addr==MAP_FAILED)return 3;
 string key;long offset;
 while(cin>>key && key!="END"){if(!(cin>>offset)||offset<0||offset>=st.st_size)return 4;dataMap[key]=addr+offset;}
 // Optional local checkpoint for evaluating a fitted BF16 normalization layer.
 alignas(16) unsigned short scales[2048];
 if(const char *name=getenv("ATHENA_NORM")){
  FILE *file=fopen(name,"rb");
  if(!file||fread(scales,2,2048,file)!=2048||fgetc(file)!=EOF)return 9;
  fclose(file);
  dataMap["language_model.model.norm.weight"]=(unsigned char*)scales;
 }
 int count,limit;
 while(cin>>count>>limit){
  if(count<1||count>100||limit<1||limit>120)return 5;
  nodes.clear();for(int i=0;i<28;i++){keys[i].clear();values[i].clear();}
  map<pair<int,int>,int> prefix;
  vector<int> leaves; vector<float> penalties;
  for(int i=0;i<count;i++){
   float factor=penalty; if(getenv("MIXED"))cin>>factor; penalties.push_back(factor);
   int n,prev=-1;if(!(cin>>n)||n<1||n>512)return 6;
   for(int j=0;j<n;j++){
    int t;if(!(cin>>t)||t<0||t>=151936)return 7;
    auto [it,fresh]=prefix.emplace(make_pair(prev,t),nodes.size());
    if(fresh)nodes.push_back({t,prev,j});
    prev=it->second;
   }
   leaves.push_back(prev);
  }
  int first=0;
  for(int step=0;step<limit;step++){
   int end=nodes.size();
   if(end>4500)return 8;
   if(first==end)break;
   V x=forward(first,end),selected;
   for(int i:leaves)if(i>=0)selected.insert(selected.end(),x.begin()+(i-first)*2048,x.begin()+(i-first+1)*2048);
   V scores=linear("language_model.model.embed_tokens",selected,2048,151936);
   int row=0;
   for(int &i:leaves){
    const float penalty=penalties[&i-leaves.data()];
    if(i<0){cout<<"-1 ";continue;}
    auto begin=scores.begin()+151936*row++;
    ++epoch;
    for(int z=i,n=0;z>=0 && n<100;z=nodes[z].parent,n++){
     int t=nodes[z].token;
     if(seen[t]!=epoch){seen[t]=epoch;begin[t]=begin[t]<0?begin[t]*penalty:begin[t]/penalty;}
    }
    int next=max_element(begin,begin+151936)-begin;
    cout<<next<<" ";
    if(next==151645||next==151643)i=-1;
    else {nodes.push_back({next,i,nodes[i].depth+1});i=nodes.size()-1;}
   }
   cout<<endl;
   first=end;
  }
  cout<<"END"<<endl;
 }
 return 0;
}
