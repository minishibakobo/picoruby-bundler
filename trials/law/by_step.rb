# which step of the rules gives which answer, and what CRuby declares about the function
root="#{ENV["S"]}/link/gen"; require "#{root}/lib/generator/core"; require "#{root}/lib/generator/cruby"
src="#{ENV["W"]}/cache/cruby/149c31e378308005379fb8ccaf649426ebb7a5e1"
all=Marshal.load(File.binread("#{ENV["S"]}/tmp/allunits.bin"))
arch=Dir["#{ENV["W"]}/work/cruby/**/ruby/config.h"].map{File.dirname(_1,2)}.first || Dir["#{ENV["W"]}/**/ruby/config.h"].map{File.dirname(_1,2)}.first
flags=["gcc","-I#{src}/include","-I#{arch}","-I#{root}/fixed"]
shapes=Unit.preprocess("#{root}/fixed/shapes.c",flags); core=Core.allocate
machine,kept=all.partition{|_,u| u.pieces.any?{|p| %w[vm.c vm_eval.c compile.c iseq.c].include?(File.basename(p.origin.to_s))}}
units=kept.map(&:last); owners=units.flat_map{core.send(:entries,_1)}.to_h
makers=units.flat_map{|u| u.functions.flat_map{_1.text.scan(Core::MAKER).flatten}}.uniq
given=Dir["#{root}/fixed/*.c"].flat_map{File.read(_1).scan(/^(?:[A-Za-z_][\w *]*[ *])?\(?([a-z_A-Z]\w+)\)?\(/).flatten}.uniq.to_h{[_1,true]}
tags=Casts.tags(units,Core.base,made:true); all.each{|_,u| u.functions.each{|p| p.source||=p.text}}
text=File.read("#{root}/lib/generator/answer.rb")[/^  def initialize.*?^  end/m]
steps=text[/\n    regions\n.*/m].scan(/^    (\w+)$/).flatten
$by=Hash.new{|h,k| h[k]=[]}; before={}
steps.each{|s| Answer.class_eval{ orig=instance_method(s); define_method(s){|*a,&b| old=@facts.transform_values{|f| f.text.dup}; r=orig.bind_call(self,*a,&b); @facts.each{|k,f| $by[s]<<k if old[k]!=f.text}; r}; private s }}
a=Answer.new(units,owners,makers,Core.opened,tags-Core.closed-[Core.base],shapes,given,[],[],Struct.new(:x){def read(*)=nil}.new)
pub={}; all.each{|_,u| u.pieces.each{|p| pub[p.name]=1 if %i[prototype function].include?(p.kind) && p.origin.to_s.include?("/include/ruby") && !p.text.match?(/\A[^{]*\bstatic\b/)}}
inl={}; all.each{|_,u| u.functions.each{|p| inl[p.name]=1 if p.origin.to_s.include?("/include/")}}
stat={}; all.each{|_,u| u.functions.each{|p| stat[p.name]=p.text.match?(/\A[^{]*\bstatic\b/)}}
steps.each{|s| puts "#{s}\t#{$by[s].size}\t#{$by[s].map{|k| "#{k}:#{owners[k] ? "R" : ""}#{pub[k] ? "P" : inl[k] ? "H" : stat[k] ? "s" : "i"}"}.join(" ")}"}
