// Train multiplicative changes to the final RMSNorm scale, holding all other weights fixed.
#define main evaluate_batch
#include "../Batch.cpp"
#undef main
#include <fstream>
struct Example { int candidates[64]; float hidden[2048]; };
int main(int argc,char**argv){
 if(argc!=3)return 1;
 int fd=open("TutorModel/model.safetensors",O_RDONLY);struct stat st;
 if(fd<0||fstat(fd,&st)||st.st_size!=1782040921)return 2;
 auto addr=(unsigned char*)mmap(nullptr,st.st_size,PROT_READ,MAP_PRIVATE,fd,0);
 if(addr==MAP_FAILED)return 3;
 string key;long offset;
 while(cin>>key && key!="END"){if(!(cin>>offset)||offset<0||offset>=st.st_size)return 4;dataMap[key]=addr+offset;}
 ifstream in(argv[1],ios::binary);
 vector<Example> examples;
 Example e;
 while(in.read((char*)&e,sizeof(e)))examples.push_back(e);
 if(examples.empty())return 5;
 Matrix embed("language_model.model.embed_tokens");
 auto original=(unsigned short*)dataMap.at("language_model.model.norm.weight");
 map<int,V> embeddings;
 for(const auto &r:examples)for(int t:r.candidates){
  if(t<0||t>=151936)return 6;
  if(!embeddings.count(t)){V w(2048);embed.unpack(t,2048,w.data());embeddings[t]=std::move(w);}
 }
 V delta(2048),m(2048),v(2048);
 for(int step=0;step<=60;step++){
  V grad(2048);
  double loss=0;int matched=0;
  for(const auto& r:examples){
   float logits[64],h[2048],back[2048]={};
   const float *w[64];
   for(int j=0;j<2048;j++)h[j]=r.hidden[j]*(1+delta[j]);
   for(int k=0;k<64;k++){
    w[k]=embeddings.at(r.candidates[k]).data();
    vDSP_dotpr(w[k],1,h,1,&logits[k],2048);
   }
   float mx=*max_element(logits,logits+64),gold=logits[0],sum=0;
   matched+=mx==gold;
   for(auto &f:logits){f=expf(f-mx);sum+=f;}
   loss+=log(sum)+mx-gold;
   for(int k=0;k<64;k++){
    float a=logits[k]/sum-(k==0);
    vDSP_vsma(w[k],1,&a,back,1,back,1,2048);
   }
   for(int j=0;j<2048;j++)grad[j]+=back[j]*r.hidden[j];
  }
  if(step==0||step==3||step==8||step==16||step==32||step==60){
   ofstream f(string(argv[2])+"/norm"+to_string(step)+".bin",ios::binary);
   for(int j=0;j<2048;j++){
    float val=bf(original+j)*(1+delta[j]);
    if(!isfinite(val))return 7;
    auto bits=__builtin_bit_cast(unsigned,val);
    unsigned short b=(bits+0x7fff+((bits>>16)&1))>>16;
    f.write((char*)&b,2);
   }
   cout<<step<<" loss="<<loss/examples.size()<<" correct="<<matched<<"/"<<examples.size()<<endl;
  }
  for(int j=0;j<2048;j++){
   float g=grad[j]/examples.size()+0.0004f*delta[j];
   m[j]=.9f*m[j]+.1f*g; v[j]=.999f*v[j]+.001f*g*g;
   float update=.012f*(m[j]/(1-powf(.9f,step+1)))/(sqrtf(v[j]/(1-powf(.999f,step+1)))+1e-7f);
   delta[j]=clamp(delta[j]-update,-.30f,.30f);
  }
 }
}
